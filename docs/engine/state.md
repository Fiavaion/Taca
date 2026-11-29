# Engine ledger: STATE (AI jobs, fields, fleet, animals, persistence)

Verification ledger for FS25 Lua engine calls used by the Taca Farm Board. Nothing here was run in the game. Every entry is backed by text on disk under `d:\AIprojects\Taca\.scratch\reference\`, or is marked UNVERIFIED.

## How to read this file

Evidence paths are relative to the reference root. These prefixes keep lines short; expand them literally:

- `LSI` = `fs25skill/skill/fs25-modding-skill/references/lua-source-index` (decompiled game Lua, but an INDEX: many functions are missing; the repo is third-party reference data only)
- `LUADOC` = `communityLuadoc/docs/script` (community LUADOC; includes decompiled function bodies; same gaps as LSI)
- `ENGDOC` = `communityLuadoc/docs/engine` (engine-side functions)
- `GS` = `fs25skill/skill/fs25-modding-skill/references/giants-source` (third-party notes: MESSAGE-TYPES.md, VERIFIED-FACTS.md)
- `FH` = `farmhand/scripts` (MIT). Its comments say "in-game <date>" where the author probed the live game; cited here as "mod-verified" (second-hand)
- `VDT` = `vdTelemetry/vdTelemetry/src` (MIT)
- `AD` = `autoDrive/scripts` (MIT)
- `CP` = `courseplay/scripts` (GPL, technique only), `TL` = `taskList` (no licence, technique only), `MS` = `mouseSteering/src` (GPL, technique only)

Status meaning:

- VERIFIED: present in decompiled game source on disk (LSI or LUADOC), or called by mods in a way that only works if it exists and a mod claims an in-game probe.
- PARTIAL: used by a mod, or named in a third-party note, but the engine definition, an argument, a return value or a value range is not on disk.
- UNVERIFIED: no evidence found. Do not code against it.

Line numbers are from the files as read on 2026-11-29. In `LUADOC/*.md` the `Code:` block is the decompiled body; `= =` and `~ =` there are rendering artefacts of `==` and `~=`.

Cross-cutting pitfalls found while reading:

1. LSI and LUADOC are incomplete. Some specialization functions are registered but have no body on disk (for example `AIJobVehicle:getJob`, `stopCurrentAIJob`, `getCurrentHelper`). Those are PARTIAL even though the name is certain.
2. Decompiled local variable names and `goto` are not reliable (`GS/DECOMPILED-CAVEATS.md`). Only names, signatures, string literals and field names were taken.
3. Farmhand and VDT in-game claims were made on FS25 about 1.20 to 1.25. Nothing was checked against the installed version.

---

## A. AI jobs

### g_currentMission.aiSystem (accessors)
- Signature: `g_currentMission.aiSystem`, `g_currentMission.aiJobTypeManager`, `g_currentMission.aiMessageManager`
- Returns: the AISystem, AIJobTypeManager and AIMessageManager instances
- Status: VERIFIED
- Evidence: LSI/ai/jobs/AIJob.lua:128 (`g_currentMission.aiSystem:stopJob`), LSI/ai/AISystem.lua:845 (`g_currentMission.aiJobTypeManager:createJob`), LSI/ai/events/AIJobStopEvent.lua (`g_currentMission.aiMessageManager:createMessage`)
- Notes: `aiSystem.isServer` is a field (LSI/ai/AISystem.lua:50). On a pure client the system exists and holds the synced job list.

### AISystem:getActiveJobs
- Signature: `g_currentMission.aiSystem:getActiveJobs()`
- Returns: the live array `self.activeJobs` of job objects. Do not modify it.
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:441; LUADOC/AI/AISystem.md (same body)
- Notes: A stopped job stays in this array until the next `AISystem:update`: `removeJob` only queues it in `jobsToRemove` (LSI/ai/AISystem.lua:423, 378-388). Filter with `job.isRunning == true` (set false in `AIJob:stop`, LSI/ai/jobs/AIJob.lua:277-280).

### Jobs started by other mods (CMP-2)
- Signature: none of Taca's own; the same `aiSystem:getActiveJobs()` list
- Returns: a job of a mod-registered type is in the list like any other, with a `jobTypeIndex` that no base `AIJobType` name maps to
- Status: PARTIAL
- Evidence: LSI/ai/AIJobTypeManager.lua:53-75 (`registerJobType` gives the next free index), :103 (`createJob` sets `job.jobTypeIndex`); courseplay/Courseplay.lua:102 and courseplay/scripts/ai/jobs/CpAIJob.lua:519-521 (Courseplay registers its job classes); courseplay/scripts/gui/pages/CpCourseGeneratorFrame.lua:1114-1117 and courseplay/scripts/specializations/CpAIBaleFinder.lua:152 (started with the game's own `AIJobStartRequestEvent`). AutoDrive: no `registerJobType` anywhere in autoDrive/ (it only creates a base FIELDWORK job, autoDrive/scripts/Specialization.lua:1518)
- Notes: Taca names the base types and shows every other job as "other" ("{vehicle}: working"), so Courseplay jobs are listed with no Courseplay-specific code. AutoDrive drives are not AI jobs and are not listed. In-game check: with Courseplay installed, start a Courseplay field job and open the Farm Board; the vehicle is under "Working now".

### AISystem:getNumActiveJobs
- Signature: `aiSystem:getNumActiveJobs()`
- Returns: integer `#self.activeJobs` (includes jobs queued for removal)
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:435
- Notes: Same one-frame lag as getActiveJobs.

### AISystem:getJobById
- Signature: `aiSystem:getJobById(jobId)`
- Returns: the job whose `job.jobId == jobId`, or nil (linear search of `activeJobs`)
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:520
- Notes: `jobId` comes from `AISystem.NEXT_JOB_ID`, assigned inside `startJob` (LSI/ai/AISystem.lua:450-451). It is session-local and not saved.

### AISystem:startJob
- Signature: `aiSystem:startJob(job, startFarmId)`
- Returns: nothing
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:447-458 (`assert(self.isServer)`, `job:setId`, `g_server:broadcastEvent(AIJobStartEvent.new(job, startFarmId))`, `startJobInternal`)
- Notes: SERVER ONLY: throws the assertion on a pure client. In single player and for a listen-server host the local game is the server. `job:start(farmId)` picks `g_helperManager:getRandomHelper()` (LSI/ai/jobs/AIJob.lua:253-263). Once running, the job bills wages (see `AIJob:updateCost` below).

### AIJobStartRequestEvent.new (client start path)
- Signature: `g_client:getServerConnection():sendEvent(AIJobStartRequestEvent.new(job, startFarmId))`
- Returns: Event. The server runs `job:getIsStartable(connection)` then `aiSystem:startJob`; the client later receives `AIJobStartRequestEvent.newServerToClient(state, jobTypeIndex)`, published on the message center under the event class.
- Status: VERIFIED
- Evidence: LSI/ai/events/AIJobStartRequestEvent.lua (`new`, `run`); LUADOC/Specializations/AIJobVehicle.md:681-683 (`toggleAIVehicle` uses it)
- Notes: The job must serialize (`readStream`/`writeStream`), so only job types registered with `aiJobTypeManager` work.

### AISystem:stopJob
- Signature: `aiSystem:stopJob(job, aiMessage)`
- Returns: nothing
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:470-480
- Notes: Works on server (stops and broadcasts `AIJobStopEvent`) and on a client (sends `AIJobStopEvent` to the server). `aiMessage` may be nil (LSI/ai/jobs/AIJob.lua:341-366 and LSI/ai/events/AIJobStopEvent.lua both handle nil). The message is serialized by registry index, so only message classes registered in `AIMessageManager` are safe in multiplayer (LSI/ai/errors/AIMessageManager.lua:66-95, 137-157).

### AISystem:stopJobById
- Signature: `aiSystem:stopJobById(jobId, aiMessage, noEventSend)`
- Returns: `true` if a job with that id was found, else `false`
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:508-517
- Notes: `noEventSend` is forwarded to `stopJob`, which takes no third argument.

### AISystem:getAILimitedReached
- Signature: `aiSystem:getAILimitedReached()`
- Returns: boolean `#self.activeJobVehicles >= g_currentMission.maxNumHirables`
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:544-546
- Notes: Explains "cannot start: worker limit reached" (`AIJobFieldWork.START_ERROR_LIMIT_REACHED`, LSI/ai/jobs/AIJobFieldWork.lua:243-250).

### AISystem:getIsPositionReachable
- Signature: `aiSystem:getIsPositionReachable(x, y, z)`
- Returns: boolean (reachability check inside `AIParameterPosition:validate`)
- Status: PARTIAL
- Evidence: LSI/ai/parameters/AIParameterPosition.lua:88 (call site only; definition not on disk)
- Notes: Body unknown; y is passed as 0.

### Vehicle:getJob and Vehicle:getLastJob
- Signature: `vehicle:getJob()` ; `vehicle:getLastJob()`
- Returns: the running `AIJob` (or nil) ; the previous job object
- Status: PARTIAL
- Evidence: registered LUADOC/Specializations/AIJobVehicle.md:625-626; used LSI/ai/jobs/AIJobFieldWork.lua:134-145 (`vehicle.getLastJob`); FH/Probe.lua:151, FH/EdgeCommands.lua:250, FH/EdgeCollectors.lua:1130 (mod-verified in game 22 Oct)
- Notes: Only the root vehicle of a vehicle train carries the job; an attached implement answers `getIsAIActive()` true but has no job (FH/Collectors.lua:464-476, mod-verified). Resolve `vehicle.rootVehicle` first. Body of `getJob` not on disk.

### Job object fields
- Signature: `job.jobId`, `job.startedFarmId`, `job.isDirectStart`, `job.helperIndex`, `job.isRunning`, `job.currentTaskIndex`, `job.tasks`, `job.jobTypeIndex`
- Returns: jobId integer (nil until started); startedFarmId integer; isDirectStart boolean; helperIndex integer (set in `start`); isRunning boolean; currentTaskIndex integer (0 = no task yet); tasks array; jobTypeIndex integer (set by `createJob`)
- Status: VERIFIED
- Evidence: LSI/ai/jobs/AIJob.lua:22-38 (constructor), :253-263 (`start` sets helperIndex, startedFarmId, isRunning), :277-280 (`stop` sets isRunning false); LSI/ai/AIJobTypeManager.lua:103 (`job.jobTypeIndex = typeIndex`)
- Notes: `currentTaskIndex` is only advanced on the server (`if self.isServer`, LSI/ai/jobs/AIJob.lua:117-160); on a client treat it as stale. `AIJob:update` stops the job with `AIMessageSuccessFinishedJob` when all tasks are done (AIJob.lua:152).

### job.vehicleParameter:getVehicle
- Signature: `job.vehicleParameter:getVehicle()` ; raw id: `job.vehicleParameter.vehicleId`
- Returns: the vehicle object, or nil if the network object is missing or `not vehicle:getIsSynchronized()`; the raw field is a network object id
- Status: VERIFIED
- Evidence: LSI/ai/parameters/AIParameterVehicle.lua:69-83; job classes: LSI/ai/jobs/AIJobFieldWork.lua:22, AIJobGoTo.lua:22, AIJobDeliver.lua:37, AIJobLoadAndDeliver.lua:38, AIJobConveyor.lua:29; FH/Farmhand.lua:245-249 (mod-verified `{isValid, type, vehicleId}`)
- Notes: All five base job classes have `vehicleParameter`. Guard anyway: mod job classes (Courseplay) may not.

### AIJob:getTitle
- Signature: `job:getTitle()`
- Returns: string. Base: `helper.title` for `g_helperManager:getHelperByIndex(self.helperIndex)`. FieldWork and GoTo override with `vehicle:getName()` (or "").
- Status: VERIFIED
- Evidence: LSI/ai/jobs/AIJob.lua:320-323; LSI/ai/jobs/AIJobFieldWork.lua:188-195; LSI/ai/jobs/AIJobGoTo.lua:106-113; overrides AIJobDeliver.lua:456, AIJobLoadAndDeliver.lua:538, AIJobConveyor.lua:87
- Notes: Base version errors when `helperIndex` is nil (job not started). Wrap in `pcall`.

### AIJob:getDescription
- Signature: `job:getDescription()`
- Returns: string: job type title; FieldWork appends " - " plus the task text (`ai_taskDescriptionDriveToField` or `ai_taskDescriptionFieldWork`); GoTo appends `ai_taskDescriptionDriveToTarget`
- Status: VERIFIED
- Evidence: LSI/ai/jobs/AIJob.lua:327-331; LSI/ai/jobs/AIJobFieldWork.lua:228-241; LSI/ai/jobs/AIJobGoTo.lua:182-193; FH/EdgeCollectors.lua:1139-1140 (mod-verified)
- Notes: The suffix uses `getTaskByIndex(self.currentTaskIndex)`, stale on a client. It is the cheapest way to say "driving to field" versus "working".

### AIJob:getHelperName
- Signature: `job:getHelperName()`
- Returns: helper title string (the worker name that appears as "(AI worker H)")
- Status: VERIFIED
- Evidence: LSI/ai/jobs/AIJob.lua:334-338
- Notes: Also fills the `%s` in `AIMessage:getMessage(job)`.

### AIJob:getTarget (FieldWork and GoTo only)
- Signature: `job:getTarget()`
- Returns: `x, z, angle`. FieldWork: `driveToTask.x, .z` and angle 0 when no direction is set; GoTo: angle may be nil. x and z are nil until `setValues` ran.
- Status: VERIFIED
- Evidence: LSI/ai/jobs/AIJobFieldWork.lua:177-186; LSI/ai/jobs/AIJobGoTo.lua:81-90; FH/EdgeCollectors.lua:1148 (mod-verified "returns x, z, angle")
- Notes: Deliver, LoadAndDeliver and Conveyor have no `getTarget` on disk: test `type(job.getTarget) == "function"`. It is the field entry point set for the job, not the field centre.

### AIJob.isDirectStart
- Signature: `job.isDirectStart` (boolean)
- Returns: true when the job was prepared with `applyCurrentState(..., isDirectStart=true)`
- Status: VERIFIED
- Evidence: LSI/ai/jobs/AIJob.lua:418-421 (`applyCurrentState` stores it); LSI/ai/jobs/AIJobFieldWork.lua:90-107 (direct start runs task 2 only)
- Notes: Direct start skips the drive-to task and works where the vehicle stands.

### AIJobType and aiJobTypeManager
- Signature: `AIJobType.GOTO | FIELDWORK | CONVEYOR | DELIVER | LOAD_AND_DELIVER` (name to index table); `aiJobTypeManager:createJob(typeIndex)`, `:getJobTypeIndex(job)`, `:getJobTypeByIndex(index)` (record has `.name`, `.title`, `.classObject`, `.index`), `:getJobTypeIndexByName(name)`
- Returns: `createJob` returns a new job with `jobTypeIndex` set, or nil for an unknown index
- Status: VERIFIED
- Evidence: LSI/ai/AIJobTypeManager.lua:30-40 (`AIJobType = self.nameToIndex`, five registrations), :81-110
- Notes: `AIJobType` exists only after `loadMapData`. Mods can register more types. Classify a job with `job:isa(AIJobFieldWork)` (FH/EdgeCollectors.lua:1025-1037) or `getJobTypeIndex(job)`.

### Base job classes
- Signature: `AIJobFieldWork`, `AIJobGoTo`, `AIJobDeliver`, `AIJobLoadAndDeliver`, `AIJobConveyor`, all `Class(X, AIJob)`
- Returns: `AIJobFieldWork` has two tasks, `driveToTask` then `fieldWorkTask`
- Status: VERIFIED
- Evidence: LSI/ai/jobs/*.lua; LSI/ai/jobs/AIJobFieldWork.lua:22-50
- Notes: FH also lists `AIJobBaleFinder` (FH/EdgeCollectors.lua:1022), which is not in the base list on disk: treat it as mod or DLC.

### g_messageCenter:subscribe
- Signature: `g_messageCenter:subscribe(messageType, callback, callbackTarget, argument, isOneShot)`
- Returns: nothing
- Status: PARTIAL
- Evidence: GS/MESSAGE-TYPES.md:10-20 (signature list; the MessageCenter source itself is not on disk); 3-argument calls: FH/Farmhand.lua:315-318, CP/gui/pages/CpCourseGeneratorFrame.lua:346-377, TL/gui/MenuTaskList.lua:125-128
- Notes: The callback is invoked as `callback(callbackTarget, ...payload)` (CP closures take `(self, job, farmId)`; FH `onAiJobStarted(self, job)`). `messageType` and `callback` must be non-nil. An event class can be the message type (`subscribe(AIJobStartRequestEvent, ...)`, CP/gui/pages/CpCourseGeneratorFrame.lua:1114). Always pass a target table so it can be removed.

### g_messageCenter:unsubscribe and unsubscribeAll
- Signature: `g_messageCenter:unsubscribe(messageType, callbackTarget[, callback])` ; `g_messageCenter:unsubscribeAll(callbackTarget)`
- Returns: nothing
- Status: PARTIAL
- Evidence: GS/MESSAGE-TYPES.md:12-13; `unsubscribeAll(self)` in base code: LSI/field/FieldManager.lua:362, LSI/field/Field.lua:104; 2-argument `unsubscribe(AIJobStartRequestEvent, self)`: CP/gui/pages/CpCourseGeneratorFrame.lua:1099; FH/Farmhand.lua:498
- Notes: `unsubscribeAll(target)` is the safe teardown. GS/patterns shows a 2-argument `unsubscribe(type, self)` while MESSAGE-TYPES.md lists 3 arguments; prefer `unsubscribeAll`.

### MessageType.AI_JOB_STARTED
- Signature: callback `(target, job, startFarmId)`
- Returns: `job` object, `startFarmId` integer
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:465 (publish); CP/gui/pages/CpCourseGeneratorFrame.lua:352 (callback shape); FH/Farmhand.lua:272
- Notes: Fires on the server and on each client when `AIJobStartEvent` arrives. The first task may not have started yet (`currentTaskIndex == 0`).

### MessageType.AI_JOB_STOPPED
- Signature: callback `(target, job, aiMessage)`
- Returns: `job` object, `aiMessage` (an `AIMessage` instance, or nil)
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:487 (publish); CP/gui/pages/CpCourseGeneratorFrame.lua:359-370 (checks `aiMessage ~= nil and job ~= nil`); FH/Farmhand.lua:277-280
- Notes: The only no-polling source for "why did the worker stop". `job.startedFarmId` identifies the farm. Fires after `job:stop(aiMessage)`, so `job.isRunning` is already false.

### MessageType.AI_JOB_REMOVED
- Signature: callback `(target, jobId)`
- Returns: integer `jobId` (the job object is already gone from `activeJobs`)
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:92 and :386 (publish); CP/gui/pages/CpCourseGeneratorFrame.lua:372
- Notes: One frame after STOPPED. Also published for every job in `AISystem:delete`.

### MessageType.AI_VEHICLE_STATE_CHANGE
- Signature: callback `(target, <first arg unknown>, vehicle)`
- Returns: the second payload value is the vehicle
- Status: PARTIAL
- Evidence: GS/MESSAGE-TYPES.md:58 (name only); CP/gui/pages/CpCourseGeneratorFrame.lua:346 (callback `function(self, _, vehicle)`)
- Notes: Publish site is not on disk; the first payload value is unknown. Use STARTED/STOPPED or poll `getIsAIActive()` instead.

### MessageType.AI_TASK_SKIPPED
- Signature: callback `(target)` (no payload)
- Returns: nothing
- Status: VERIFIED
- Evidence: LUADOC/Events/AIJobSkipTaskEvent.md:107
- Notes: Not needed by the Farm Board.

### MessageType.VEHICLE_ADDED and VEHICLE_REMOVED
- Signature: callback `(target)` (no payload)
- Returns: nothing
- Status: VERIFIED
- Evidence: LSI/VehicleSystem.lua:240 and :259 (publish with no arguments); GS/MESSAGE-TYPES.md:36
- Notes: Fires for every vehicle object, including implements, pallets and bales. Use as a dirty flag and rebuild from `vehicleSystem.vehicles`.

### MessageType.VEHICLE_PLAYER_ENTERED and VEHICLE_PLAYER_LEFT
- Signature: callback `(target, ...)`, payload unknown
- Returns: unknown
- Status: UNVERIFIED
- Evidence: name only, GS/MESSAGE-TYPES.md:161-162; no publish site on disk
- Notes: Settle by logging the payload once in game.

### MessageType.VEHICLE_REPAIRED, VEHICLE_REPAINTED, VEHICLE_RESET
- Signature: `VEHICLE_REPAIRED(vehicle, atSellingPoint)`, `VEHICLE_REPAINTED(vehicle)`, `VEHICLE_RESET(vehicle, newVehicle)` (callback gets the target first)
- Returns: vehicle objects
- Status: VERIFIED
- Evidence: LUADOC/Events/WearableRepairEvent.md:125, LUADOC/Events/WearableRepaintEvent.md:122, LUADOC/Vehicles/Vehicle.md:6067
- Notes: Cheap triggers to refresh broken/worn cards.

### AIMessage classes (full list) and registry names
- Signature: 27 classes registered by `AIMessageManager:loadMapData`. Errors (24, each named `AIMessageError<X>`): BlockedByObject, CouldNotPrepare, FieldNotOwned, FieldNotReady, GraintankIsFull, ImplementWrongWay, LoadingStationDeleted, NoFieldFound, NoPalletsLoaded, NoValidFillTypeLoaded, NoVineFound, NotReachable, OutOfFill, OutOfFuel, OutOfMoney, PalletsFull, ThreshingNotAllowed, Unknown, UnloadingStationDeleted, UnloadingStationFull, VehicleBroken, VehicleDeleted, VineyardNotSupported, WrongSeason. Success (3): `AIMessageSuccessFinishedJob`, `AIMessageSuccessSiloEmpty`, `AIMessageSuccessStoppedByUser`.
- Returns: registry key is the upper-case name, for example `ERROR_OUT_OF_FUEL`, `ERROR_UNLOADINGSTATION_FULL`, `SUCCESS_STOPPED_BY_USER`
- Status: VERIFIED
- Evidence: LSI/ai/errors/AIMessageManager.lua:66-95 (all registrations); file list LSI/ai/errors/; LUADOC/Errors/ (30 files)
- Notes: There is NO base class `AIMessageError` or `AIMessageSuccess` as a global (FH/Farmhand.lua:121-129, mod-verified: "AIMessageError is not a global"). FH also lists `AIMessageErrorIsFull`, `CannotFindPath`, `WrongBaleType`, `AIMessageSuccessWorkFinished` (FH/Farmhand.lua:77-93); none is in the decompiled registry, so do not use them. Mods can register extra classes.

### AIMessage error versus success
- Signature: `aiMessage:getType()` returns `AIMessageType.ERROR` (base default) or `AIMessageType.OK`; `AIJob:showNotification` also branches on `AIMessageType.INFO`
- Returns: enum value
- Status: PARTIAL
- Evidence: LSI/ai/errors/AIMessage.lua:43-45 (default ERROR); overrides returning OK: AIMessageSuccessFinishedJob.lua, AIMessageSuccessSiloEmpty.lua, AIMessageSuccessStoppedByUser.lua; explicit ERROR: AIMessageErrorNoPalletsLoaded.lua, AIMessageErrorPalletsFull.lua; LSI/ai/jobs/AIJob.lua:350-361 (OK, INFO, else critical notification)
- Notes: The numeric values of `AIMessageType.*` are not on disk, only the names: compare against the constants. No class returns INFO. Success means the three SUCCESS classes; everything else is an error. Only `AIMessageSuccessStoppedByUser` means the player dismissed the worker; `FinishedJob` means the job completed.

### Identify the class of an aiMessage
- Signature: `aiMessage:isa(AIMessageErrorOutOfFuel)` ; `ClassUtil.getClassNameByObject(aiMessage)` ; `g_currentMission.aiMessageManager:getMessageIndex(aiMessage)` then `aiMessageManager.messages[index].name`
- Returns: boolean ; class name string ; registry index, then a record `{name = "ERROR_OUT_OF_FUEL", classObject = ...}`
- Status: VERIFIED for the registry route (`getMessageIndex` plus `messages[index].name`); PARTIAL for `isa` and `getClassNameByObject` on a message
- Evidence: registry: LSI/ai/errors/AIMessageManager.lua:61-95 (`loadMapData` fills `self.messages` in registration order), :106-131 (`registerMessage` stores `{name = name:upper(), classObject}` and `classObjectToIndex[classObject]`), :137-145 (`getMessageIndex(messageObject)` = `classObjectToIndex[ClassUtil.getClassObjectByObject(messageObject)]`, nil for an unknown class); `isa`: CP/specializations/CpAIWorker.lua:350, FH/Farmhand.lua:95-120 (mod-verified; `pairs(_G)` does not list these classes); `ClassUtil.getClassNameByObject`: LSI/ai/jobs/AIJobFieldWork.lua:170 (used on a job)
- Notes: Taca uses the registry route (AiAdapter): one call, no list of globals, and the record name is the upper-case registry key, so the mapping table is keyed by those 27 names. `getMessageIndex` matches the exact class only: a mod's subclass, a mod's own unregistered class and a nil message all give nil, which Taca reads as "unknown". `messages` is a plain field the manager's own methods use, not a documented API. `getType()` and `class()` also exist on instances (FH/Farmhand.lua:200-208).

### AIMessage:getMessage and getI18NText (player-facing text)
- Signature: `aiMessage:getMessage(job)` ; `aiMessage:getI18NText()`
- Returns: `getMessage` is `string.format(getI18NText(), job:getHelperName() or "Unknown")` (empty string when no text); `getI18NText` is a localised template with `%s` for the worker name. Keys follow `ai_messageError<Name>` and `ai_messageSuccess<Name>`; exceptions: GraintankIsFull uses `ai_messageErrorTankIsFull`.
- Status: PARTIAL
- Evidence: LSI/ai/errors/AIMessage.lua:23-41 (`getMessage`); `getI18NText` at line 23 of each LSI/ai/errors/AIMessage<Error|Success>*.lua; FH/Farmhand.lua:177-180 (calls it behind `type(msg.getI18NText) == "function"`); CP/gui/pages/CpCourseGeneratorFrame.lua:360-361 (`aiMessage:getMessage(job)`)
- Notes: `AIMessageErrorBlockedByObject` has NO `getI18NText` in the decompiled source (19-line file, only `new`), the base `AIMessage` has none either, and `AIMessageErrorCouldNotPrepare` calls it without defining it. `getMessage` on those may throw: call inside `pcall` and fall back to our own text per class. The English strings are not on disk (game l10n absent), so none are quoted here.

### AIMessageErrorCouldNotPrepare.new
- Signature: `AIMessageErrorCouldNotPrepare.new(vehicle)` (the only message constructor with an argument)
- Returns: message with `self.vehicle`; its text is `string.format(i18n, helperName, vehicleName)`
- Status: VERIFIED
- Evidence: LSI/ai/errors/AIMessageErrorCouldNotPrepare.lua:1-30; raised at LSI/ai/tasks/AITaskDriveTo.lua:98 after the prepare timeout
- Notes: Serialized with `NetworkUtil.writeNodeObject`. Our code never needs to construct it.

### Where the game raises each stop reason
- Signature: `vehicle:stopCurrentAIJob(AIMessage*.new())` call sites, and `AIJob` itself
- Returns: cause to class map: no seed/fertiliser/spray in a tank gives OutOfFill; field boundary problems give NoFieldFound, FieldNotOwned, FieldNotReady; blocked path gives NotReachable; balance below pending wage cost gives OutOfMoney; end of work gives FinishedJob
- Status: PARTIAL
- Evidence: OutOfFill: LUADOC/Specializations/Sprayer.md:1957, SowingMachine.md:1708, FertilizingSowingMachine.md:198 and :214, FertilizingCultivator.md:130, TreePlanter.md:1735; FieldNotOwned/NoFieldFound/FieldNotReady/Unknown: LUADOC/AI/AIDriveStrategyFieldCourse.md:95-98, :124, :376, :383; NotReachable: LUADOC/Specializations/AIDrivable.md:1061; FinishedJob: LUADOC/Specializations/AIFieldWorker.md:208 and LSI/ai/jobs/AIJob.lua:152; OutOfMoney: LSI/ai/jobs/AIJob.lua:178; CouldNotPrepare: LSI/ai/tasks/AITaskDriveTo.lua:98; StoppedByUser: LUADOC/Specializations/AIJobVehicle.md:353, :666-668
- Notes: Raise sites for OutOfFuel, VehicleBroken, BlockedByObject, GraintankIsFull are not on disk. A combine warns at 0.8 x capacity and again when full (`ai_messageErrorTankIsNearlyFull`, `ai_messageErrorTankIsFull`, LUADOC/AI/AIDriveStrategyCombine.md:101-125): 0.8 is the game's own "nearly full" threshold. The `helperBuyFuel/Seeds/Fertilizer` flags in `missionInfo` (FH/EdgeCollectors.lua:620-624, mod-verified names) decide whether the helper buys supplies instead of stopping.

### AIMessageSuccessStoppedByUser.new
- Signature: `AIMessageSuccessStoppedByUser.new()` then `aiSystem:stopJob(job, msg)` (or `vehicle:stopCurrentAIJob(msg)`)
- Returns: message instance (type OK, text key `ai_messageSuccessStoppedByUser`)
- Status: VERIFIED
- Evidence: LSI/ai/errors/AIMessageSuccessStoppedByUser.lua; LUADOC/Specializations/AIJobVehicle.md:353 and :666-668 (the game's own hire toggle); FH/EdgeCommands.lua:223-264 (`stopWorker`: checks `getIsAIActive()` and `getCanStopAIVehicle()`, builds the message, calls `aiSystem:stopJob(job, msg)`, falls back to `vehicle:stopCurrentAIJob(msg)`; "both exist (in-game 22 Oct)")
- Notes: `getCanStopAIVehicle` is registered (LUADOC/Specializations/AIJobVehicle.md:611) but its body is not on disk. Stopping a worker must be an explicit user action.

### vehicle:stopCurrentAIJob
- Signature: `vehicle:stopCurrentAIJob(aiMessage)`
- Returns: nothing
- Status: PARTIAL
- Evidence: registered LUADOC/Specializations/AIJobVehicle.md:604; called by the game at LUADOC/AI/AIDriveStrategyFieldCourse.md:95; FH/EdgeCommands.lua:255-257 (mod-verified)
- Notes: Body not on disk.

### Start field work where the vehicle stands (AutoDrive technique)
- Signature: `job = g_currentMission.aiJobTypeManager:createJob(AIJobType.FIELDWORK)` ; `job:applyCurrentState(vehicle, g_currentMission, vehicle:getOwnerFarmId(), isDirectStart)` ; `job:setValues()` ; `ok, err = job:validate(vehicle:getOwnerFarmId())` ; `g_currentMission.aiSystem:startJob(job, vehicle:getOwnerFarmId())`
- Returns: `validate` returns `isValid, errorMessage`; for FieldWork it validates only the vehicle parameter (needs `vehicle.setAITarget`), not the position
- Status: VERIFIED
- Evidence: AD/Specialization.lua:1499-1530 (full sequence); LSI/ai/jobs/AIJobFieldWork.lua:134-165 (`applyCurrentState`), :199-213 (`setValues`), :215-226 (`validate`)
- Notes: Order matters: `applyCurrentState` fills vehicle, position and angle (vehicle root, or the last FieldWork job's position unless `isDirectStart`), then `setValues` pushes them into the tasks. `isDirectStart=true` forces task 2 (no drive-to). AutoDrive calls it only when `vehicle:getIsOnField()` and reuses `vehicle:getLastJob()` if that is a FieldWork job within 10 m. The field boundary is detected by the drive strategy at the start point; failures arrive as stop messages NoFieldFound, FieldNotOwned, FieldNotReady (LUADOC/AI/AIDriveStrategyFieldCourse.md:95-98, 376-383). Check `vehicle:getCanStartAIVehicle()` and `job:getIsStartable(nil)` before starting.

### Send a vehicle to a field point, then work (built into AIJobFieldWork)
- Signature: after `applyCurrentState(vehicle, g_currentMission, farmId, false)` call `job.positionAngleParameter:setPosition(x, z)` and `job.positionAngleParameter:setAngle(angleRad)`, then `job:setValues()`, `job:validate(farmId)`, `aiSystem:startJob(job, farmId)`
- Returns: `getStartTaskIndex()` returns task 1 (drive-to) when the vehicle is 3 m or more from (x, z), else task 2 (field work); `isDirectStart` forces task 2
- Status: PARTIAL
- Evidence: LSI/ai/jobs/AIJobFieldWork.lua:22-50 (two tasks), :90-107 (`getStartTaskIndex`, `vector2Length < 3`), :199-213 (`setValues` feeds `driveToTask:setTargetPosition(x, z)` and `setTargetDirection`); LSI/ai/tasks/AITaskDriveTo.lua (`startDriving` calls `vehicle:setAITarget`; `onTargetReached` finishes the task); same setter calls on a GOTO job: LSI/ai/AISystem.lua:845-850
- Notes: This answers the RESEARCH.md §3.10 OPEN item in principle: the base job already chains "drive to the point, then work". NOT on disk: whether `AIDriveStrategyFieldCourse` accepts an arbitrary interior point, and what the implement does at the stop. In-game check: set (x, z) to `field.posX/posZ` and watch. `AIParameterPositionAngle:setAngle(rad)` wraps to 0..2pi and snaps to `snappingAngle` (LSI/ai/parameters/AIParameterPositionAngle.lua:68-80); `applyCurrentState` sets the snapping angle from the vehicle.
- Spike S8 (provisional, 2026-11-29): Taca's `ai.sendToField` returns `false, "disabled"`. Links on disk: `createJob(AIJobType.FIELDWORK)` (AD/Specialization.lua:1518), `applyCurrentState`, `setValues`, `validate`, `getIsStartable`, `startJob` (server). Links NOT on disk: (1) that the field course strategy builds a course for the field around an arbitrary interior target such as `field.posX/posZ`, rather than failing with NoFieldFound; (2) that the drive-to task reaches a distant field over roads (AutoDrive only starts a FieldWork job when `vehicle:getIsOnField()`; the game's own map-page "create job" code is not on disk); (3) what happens to the implements on arrival (unfold, lower, turn on). Starting a job also starts wages (`AIJob:updateCost`). The in-game check that settles it: from the console, run the sequence on a parked tractor with a cultivator 500 m from an owned field, target `field.posX/posZ`, twice; pass = it drives there and works the field both times with no stop message.

### AIJobGoTo to a world position
- Signature: `job = aiJobTypeManager:createJob(AIJobType.GOTO)` ; `job.vehicleParameter:setVehicle(vehicle)` ; `job.positionAngleParameter:setPosition(x, z)` ; `job.positionAngleParameter:setAngle(rad)` ; `job:setValues()` ; `ok, err = job:validate(farmId)` ; `aiSystem:startJob(job, farmId)`
- Returns: `validate` returns `isValid, errorMessage` (checks the vehicle and `getIsPositionReachable`); the error is a localised string
- Status: VERIFIED
- Evidence: LSI/ai/AISystem.lua:831-860 (the game's own `gsAIStart` console command builds exactly this, with `g_localPlayer.farmId`); LSI/ai/jobs/AIJobGoTo.lua:147-180; LSI/ai/parameters/AIParameterPosition.lua:83-92
- Notes: `getIsAvailableForVehicle` needs `vehicle.createAgent`, `vehicle.setAITarget` and `getCanStartAIVehicle()` (LSI/ai/jobs/AIJobGoTo.lua:92-104). No reference on disk chains a GoTo job into a later field job; the single FieldWork job above is the supported route.

### job:getIsStartable and getIsStartErrorText
- Signature: `job:getIsStartable(connection)` returns `ok, stateCode`; `AIJobFieldWork.getIsStartErrorText(state)` returns a localised string
- Returns: state is one of `AIJobFieldWork.START_ERROR_LIMIT_REACHED`, `_VEHICLE_DELETED`, `_NO_PERMISSION`, `_VEHICLE_IN_USE`, or `AIJob.START_SUCCESS`
- Status: VERIFIED
- Evidence: LSI/ai/jobs/AIJobFieldWork.lua:243-280; LSI/ai/jobs/AIJobGoTo.lua:195-229; LSI/ai/jobs/AIJob.lua:441-443
- Notes: Permission is `g_currentMission:getHasPlayerPermission("hireAssistant", connection, vehicle:getOwnerFarmId())`. Numeric constant values are not on disk.

### vehicle:getIsAIActive
- Signature: `vehicle:getIsAIActive()`
- Returns: boolean. Base `Vehicle:getIsAIActive` returns the attacher vehicle's value or false; `AIJobVehicle` overrides to `superFunc(self) or self.spec_aiJobVehicle.job ~= nil`
- Status: VERIFIED
- Evidence: LUADOC/Vehicles/Vehicle.md:1823-1836; LUADOC/Specializations/AIJobVehicle.md:169-185; VDT/collect/FleetExporter.lua:229; FH/Collectors.lua:464-476 (mod-verified: an attached implement also answers true)
- Notes: Use the root vehicle. AutoDrive and Courseplay may drive without a game AI job: AutoDrive keeps `vehicle.ad.stateModule:isActive()` (FH/EdgeCommands.lua:233-241, UNPROVEN in game per FH).

### vehicle:getCanStartAIVehicle
- Signature: `vehicle:getCanStartAIVehicle()`
- Returns: boolean. False when `g_currentMission.disableAIVehicle`, farm is `AccessHandler.EVERYONE`, the spec forbids AI jobs, AI start is disallowed, there is no `getAIDirectionNode()`, the worker limit is reached, AI is already active, or `self.isBroken`
- Status: VERIFIED
- Evidence: LUADOC/Specializations/AIJobVehicle.md:29-85
- Notes: `isBroken` is the drowned-machine flag, not wear (see C wear entries).

### vehicle:getIsAIJobSupported
- Signature: `vehicle:getIsAIJobSupported(aiJobClassName)`, for example `"AIJobFieldWork"` (compared case-insensitively against `spec.supportedJobTypes`)
- Returns: boolean (true when the vehicle XML lists no restriction)
- Status: VERIFIED
- Evidence: LUADOC/Specializations/AIJobVehicle.md:191-215; call with `ClassUtil.getClassNameByObject(self)`: LSI/ai/jobs/AIJobFieldWork.lua:167-170
- Notes: Pair with `AIJobFieldWork:getIsAvailableForVehicle(vehicle)`, which also needs `vehicle.getCanStartFieldWork` and `vehicle:getCanStartFieldWork()`.

### vehicle:getAIModeSelection and setAIModeSelection
- Signature: `vehicle:getAIModeSelection()` ; `vehicle:setAIModeSelection(aiMode[, noEventSend])`
- Returns: current mode integer. `AIModeSelection.MODE.WORKER` is the only mode name seen on disk; `setAIModeSelection(nil)` cycles and wraps at `AIModeSelection.NUM_MODES`
- Status: VERIFIED
- Evidence: LUADOC/Specializations/AIModeSelection.md:188-203 and :718-745; LUADOC/Specializations/AIJobVehicle.md:333-342 (stops the job when the mode leaves WORKER)
- Notes: Other mode names and their numbers are not on disk. Not needed by the Farm Board except to explain "AI mode is not Worker".

### vehicle:getCurrentHelper
- Signature: `vehicle:getCurrentHelper()`
- Returns: helper record with `.name` (used in the combine's notification string)
- Status: PARTIAL
- Evidence: LUADOC/AI/AIDriveStrategyCombine.md:109 (`self.vehicle:getCurrentHelper().name`); registered LUADOC/Specializations/AIJobVehicle.md:614
- Notes: Body not on disk; assume nil when no job runs.

### AIJob:updateCost (AI wages: the engine spends money here)
- Signature: `job:getPricePerMs()` is 0.0004 (base) or 0.0005 (FieldWork); `updateCost(dt)` charges `price * dt * EconomyManager.getCostMultiplier()` through `g_currentMission:addMoney(-pending, startedFarmId, MoneyType.AI, true)` once pending exceeds 25, and stops the job with `AIMessageErrorOutOfMoney` when the balance would go negative
- Returns: number
- Status: VERIFIED
- Evidence: LSI/ai/jobs/AIJob.lua:168-188 and :203-206; LSI/ai/jobs/AIJobFieldWork.lua:282-284; FH/EdgeCollectors.lua:1205-1222 (mod-verified `getPricePerMs() == 0.0005`)
- Notes: Starting any AI job spends money continuously. `startJob` is the only wage-incurring call in this ledger: make it an explicit user action.

---

## B. Fields

### g_fieldManager.fields and g_fieldManager:getFields
- Signature: `g_fieldManager.fields` (array) ; `g_fieldManager:getFields()`
- Returns: array of Field objects. `fields` is a plain Lua array (`ipairs`, `#`); `getFields()` returns the field list (body not on disk).
- Status: PARTIAL
- Evidence: field array: LSI/field/FieldManager.lua:70, :122, :431-440 (`ipairs(self.fields)`), VDT/collect/FieldInfoExporter.lua:251; `getFields`: FH/Collectors.lua:653, FH/EdgeCollectors.lua:216, FH/Probe.lua:71 (header FH/Collectors.lua:1-4 says verified in game 20 Jul 2026)
- Notes: `getFields` is not defined in LSI or LUADOC. Use `g_fieldManager.fields` (verified) or `getFields()` inside a nil-guard. Includes unowned fields: filter by ownership.

### g_fieldManager:getFieldById
- Signature: `g_fieldManager:getFieldById(fieldId)`
- Returns: Field or nil
- Status: VERIFIED
- Evidence: LSI/field/FieldManager.lua:181 and :389 (call sites in base code; body not on disk)
- Notes: `fieldId` is the number `field:getId()` returns.

### Field:getId, getFarmland, getAreaHa, getName, getFieldState
- Signature: `field:getId()`, `field:getFarmland()`, `field:getAreaHa()`, `field:getName()`, `field:getFieldState()`
- Returns: `getId` integer field number (NOT a field named `fieldId`); `getFarmland` the farmland object; `getAreaHa` hectares; `getFieldState` the cached `FieldState`
- Status: PARTIAL
- Evidence: `getId`: LSI/field/FieldManager.lua:431-440 (base call sites); FH/Collectors.lua:547-548 ("getId() is a METHOD, f.fieldId does not exist", mod-verified); `getFarmland`/`getFieldState`: FH/Collectors.lua:553-558, FH/EdgeCollectors.lua:290; `getAreaHa`: FH/Collectors.lua:555; `getName`: FH/Probe.lua:409 (call probed only); no bodies on disk
- Notes: Plain fields are safer: `field.areaHa` (LSI/field/Field.lua:84, mod-verified FH/EdgeCollectors.lua:296 "areaHa is a plain field"), `field.farmland`, `field.fieldState`, `field.name` (nil unless the map sets a `name` attribute, LSI/field/Field.lua:55).

### Field fields: position, name, polygon
- Signature: `field.posX`, `field.posZ`, `field.areaHa`, `field.angle`, `field.name`, `field.polygonPoints`, `field.teleportNode`, `field.nameIndicator`, `field.farmland`, `field.fieldState`
- Returns: `posX/posZ` come from `MathUtil.getPolygonLabel(polygonPoints, 1)` (a label point inside the polygon, not the centroid); `areaHa = sqm / 10000`
- Status: VERIFIED
- Evidence: LSI/field/Field.lua:24-41 (constructor), :50-95 (`load`: posX/posZ line 86, areaHa line 84, teleportNode line 89)
- Notes: `posX/posZ` default to 0 until `load` ran. `field.farmland` may be nil on a malformed map; guard it.

### field:getCenterOfFieldWorldPosition
- Signature: `field:getCenterOfFieldWorldPosition()`
- Returns: `x, z` (as used by VDT, which falls back to `field.posX, field.posZ`)
- Status: VERIFIED (base call site; body not on disk)
- Evidence: LSI/field/FieldManager.lua:125 (`local posX, posZ = field:getCenterOfFieldWorldPosition()` in `loadMapData`, then `getFarmlandAtWorldPosition(posX, posZ)`); guarded call at VDT/collect/FieldInfoExporter.lua:132-146
- Notes: Corrected 2026-11-29 (was UNVERIFIED). Taca still samples at `field.posX, field.posZ`: the label point lies inside the polygon, while a centre may fall outside a concave field.

### Field ownership: farmland owner
- Signature: `g_farmlandManager:getFarmlandOwner(farmlandId)` ; `field.farmland.farmId` ; `field.farmland.isOwned`
- Returns: farm id integer; 0 (`FarmlandManager.NO_OWNER_FARM_ID`) when nobody owns it; `FarmlandManager.NOT_BUYABLE_FARM_ID` for unbuyable land
- Status: VERIFIED
- Evidence: LUADOC/Economy/FarmlandManager.md:432-460 (`getFarmlandOwner`, "Returns 0 if land is not owned by anyone"); LUADOC/Economy/Farmland.md:94-97 (fields `isOwned`, `farmId = FarmlandManager.NO_OWNER_FARM_ID`); LSI/base/MapOverlayGenerator.lua (uses `getFarmlandOwner` and `NOT_BUYABLE_FARM_ID`); FH/EdgeCollectors.lua:385-400 (ownership = `f.farmland.farmId == farmId`; "fieldState.ownerFarmId read 15 on owned fields, so it is ignored")
- Notes: Do NOT use `fieldState.ownerFarmId` (reads wrong values per FH). `field:getOwner()` is UNVERIFIED (no hit on disk). `FarmlandManager.NO_OWNER_FARM_ID` is a constant whose number is not on disk.

### Farmland lookups by position
- Signature: `g_farmlandManager:getFarmlandIdAtWorldPosition(x, z)` ; `g_farmlandManager:getFarmlandAtWorldPosition(x, z)` ; `g_farmlandManager:getOwnerIdAtWorldPosition(x, z)` ; `g_farmlandManager:getFarmlandById(id)`
- Returns: farmland id (0 = not valid/buyable land) ; farmland object ; owner farm id ; farmland object
- Status: VERIFIED
- Evidence: LUADOC/Economy/FarmlandManager.md:344-366, :397-420, :368-390, :718-740
- Notes: FH states `g_fieldManager:getFieldAtWorldPosition` does NOT exist (FH/Collectors.lua:648); match field to position via `field.farmland.id == farmlandId` (FH/Collectors.lua:649-660, mod-verified), or through the farmland's own field link (next entry).

### Farmland to field link
- Signature: `farmland.field` (plain field); `g_fieldManager.farmlandIdFieldMapping[farmlandId]`
- Returns: the Field on that farmland, or nil (farmland without a field)
- Status: VERIFIED (field in the constructor and the base linking code; the setter body is not on disk)
- Evidence: LUADOC/Economy/Farmland.md:133 (`self.field = nil` in the constructor); LSI/field/FieldManager.lua:161-165 (`field:setFarmland(farmland)`, `farmland:setField(field)`, `self.farmlandIdFieldMapping[farmland.id] = field`), :71 (the mapping table)
- Notes: Used to name the field an AI job works on: `getTarget()` x, z, then `getFarmlandAtWorldPosition`, then `farmland.field:getId()`. One field per farmland (the base code logs an error for a second one).

### Current farm id
- Signature: `g_currentMission:getFarmId()` ; `g_localPlayer.farmId`
- Returns: farm id integer of the local player
- Status: VERIFIED
- Evidence: LUADOC/Misc/BaleManager.md:146 and LUADOC/Events/PlaceableObjectStorageErrorEvent.md:118 (`g_currentMission:getFarmId()`); LUADOC/AI/AISystem.md:779 and AIDriveStrategyCombine.md:108 (`g_localPlayer.farmId`)
- Notes: Re-read it every time (the player can change farm: `MessageType.PLAYER_FARM_CHANGED`, GS/MESSAGE-TYPES.md:42). On a dedicated server there is no local player.

### FieldState fields (soil and crop snapshot)
- Signature: `FieldState.new()` then fields `fruitTypeIndex`, `growthState`, `groundType`, `sprayLevel`, `limeLevel`, `plowLevel`, `rollerLevel`, `stubbleShredLevel`, `stoneLevel`, `weedState`
- Returns: plain numbers. Defaults: `fruitTypeIndex = FruitType.UNKNOWN`, `groundType = FieldGroundType.NONE`, the rest 0
- Status: VERIFIED
- Evidence: LSI/field/FieldState.lua:17-37; reads on a cached state mod-verified at FH/Collectors.lua:548-600 (header says verified in game, "spray, lime, plough, weeds, stones, roller")
- Notes: Constructor and fields are on disk. Level fields are raw density-map values, not percentages.

### FieldState:update(x, z)
- Signature: `state:update(worldX, worldZ)`
- Returns: nothing (fills the fields above from the density maps at that point)
- Status: VERIFIED (base call site on a fresh state; body not on disk)
- Evidence: LUADOC/Contracts/FieldManager.md:394-402 (the game's own debug map: `local fieldState = FieldState.new()`, then `fieldState:update(centerX, centerZ)`, then reads `fieldState.groundType`); used (pcall-guarded) at VDT/collect/FieldInfoExporter.lua:158-165
- Notes: Corrected 2026-11-29 (was PARTIAL): the fresh-state pattern is the game's own. `FieldState.new(customMt)` is a plain function: call it with a dot, never a colon. Whether `field:getFieldState()` is refreshed by the engine each frame is still UNVERIFIED, so Taca uses the fresh state. Sampling the label point means a mixed field reads one spot only. Cost of one call is not on disk (spike S7).

### FieldState maximum values for percent
- Signature: `g_currentMission.fieldGroundSystem:getMaxValue(FieldDensityMap.SPRAY_LEVEL)`
- Returns: max level integer. `sprayPercent = sprayLevel / max`
- Status: VERIFIED for SPRAY_LEVEL, PLOW_LEVEL and LIME_LEVEL; roller and stubble not seen
- Evidence: LSI/field/FieldManager.lua:102-104 (`fieldGroundSystem:getMaxValue(FieldDensityMap.SPRAY_LEVEL)`, and for PLOW_LEVEL and LIME_LEVEL behind `Platform.gameplay.usePlowCounter` / `useLimeCounter`); VDT/collect/FieldInfoExporter.lua:83-97 (pcall-guarded)
- Notes: Corrected 2026-11-29 (was PARTIAL; the calls are in base code). Taca uses only the spray maximum (can the crop take more fertiliser) and treats lime and plough as "zero or not zero", as the game's own needs-lime and needs-plough tests do.

### FruitTypeDesc growth predicates
- Signature: `desc:getIsGrowing(gs)`, `getIsHarvestable(gs)`, `getIsPreparable(gs)`, `getIsCut(gs)`, `getIsWithered(gs)`; fields `numGrowthStates`, `minHarvestingGrowthState`, `maxHarvestingGrowthState`, `witheredState`, `cutState`, `preparedGrowthState`, `minPreparingGrowthState`, `maxPreparingGrowthState`
- Returns: boolean for predicates. `witheredState` is nil for GRASS, MEADOW and POPLAR
- Status: VERIFIED
- Evidence: LSI/fruits/FruitTypeDesc.lua:876, :926, :934-950; LUADOC/Fruits/FruitTypeDesc.md:371 (`getIsWithered`); FH/Collectors.lua:560-595 (field-level classification, "VERIFIED 22 Jul across all 26 crops"); VDT/collect/FieldInfoExporter.lua:47-71 (ladder: cut, withered, growing, preparable, harvestable)
- Notes: Growth states are discrete ids, not a timeline (POTATO harvest 9 sits above withered 7). Use the predicates or equality, never a `>` threshold. OILSEEDRADISH has `witheredState == minHarvestingGrowthState`, so report it as a mulch cover crop, not a loss (FH/Collectors.lua:570-577).

### g_fruitTypeManager lookups
- Signature: `g_fruitTypeManager:getFruitTypeByIndex(i)`, `getFruitTypeByName(n)`, `getFruitTypeNameByIndex(i)`, `getFillTypeNameByFruitTypeIndex(i)`
- Returns: FruitTypeDesc / name string
- Status: VERIFIED for the first three; PARTIAL for `getFillTypeNameByFruitTypeIndex` (usage only)
- Evidence: LSI/fruits/FruitTypeManager.lua:226, :234, :251; FH/Collectors.lua:565 (usage); `desc.fillType.title` at VDT/collect/FieldInfoExporter.lua:171 gives the display title
- Notes: Use `desc.fillType.title` for the crop display name.

### Mission rule flags that gate "needs" suggestions
- Signature: `g_currentMission.missionInfo.plowingRequiredEnabled`, `.limeRequired`, `.weedsEnabled`, `.stonesEnabled`
- Returns: booleans
- Status: VERIFIED
- Evidence: LSI/base/MapOverlayGenerator.lua:345, :732 (limeRequired); LUADOC/GUI/MapOverlayGenerator.md:355, :372, :389, :909 (weedsEnabled, stonesEnabled, plowingRequiredEnabled); VDT/collect/FieldInfoExporter.lua:213-222 (needs-plow = `plowLevel == 0` and the flag; needs-lime = `limeLevel == 0` and the flag)
- Notes: Never suggest plow, lime, weeding or stone picking when the flag is false. Precision Farming replaces the lime and spray info: VDT skips them when PF is active.

### Precision Farming detection
- Signature: `g_modIsLoaded["FS25_precisionFarming"] == true`
- Returns: boolean
- Status: VERIFIED (the `g_modIsLoaded` global: shell-ui.md "Detecting other mods"; the mod name: one MIT mod)
- Evidence: VDT/integrations/PrecisionFarming.lua:43-44 (`MOD_NAME = "FS25_precisionFarming"`, "the exact gate the game's own code uses"), :136-141 (`isActive`); VDT/collect/FieldInfoExporter.lua:173 and following (omits lime, spray and yield when active)
- Notes: The mod name is on disk only in VDT; if PF is ever renamed, the lime and spray advice reappears under PF. In-game check: `print(g_modIsLoaded.FS25_precisionFarming)` with PF on.

### Weed state title
- Signature: `g_currentMission.weedSystem:getFieldInfoStates()[weedState]`
- Returns: title string or nil; `weedState == 0` means none
- Status: PARTIAL
- Evidence: VDT/collect/FieldInfoExporter.lua:105-129 (pcall-guarded; mirrors the HUD per its comment); no body on disk
- Notes: Optional. A plain "has weeds" test (`weedState > 0` and `weedsEnabled`) needs no call.

### FieldGroundType
- Signature: global enum with members `NONE`, `PLOWED`, `CULTIVATED`, `SOWN`, `GRASS`, `ROLLED_SEEDBED`, `STUBBLE_TILLAGE`, `SEEDBED`, `GRASS_CUT`, `ROLLER_LINES`, `PLANTED`, `HARVEST_READY`; `FieldGroundType.getValueByType(member)` (member to density-map value), `getTypeByValue(value)` (the reverse), `getValueByName`, `getByName`
- Returns: `FieldState.groundType` holds the MEMBER (the type), not the density value; `NONE` means not farmable (the debug map treats `groundType == 0` as empty)
- Status: VERIFIED
- Evidence: members: LUADOC/GUI/MapOverlayGenerator.md:263-284 (CULTIVATED, PLOWED, STUBBLE_TILLAGE, SEEDBED, ROLLED_SEEDBED), LUADOC/Contracts/FieldManager.md:168 and :288-310 (SOWN, CULTIVATED, PLOWED), LUADOC/Specializations/Mower.md:655-661 (GRASS, SOWN, HARVEST_READY), GRASS_CUT (LUADOC/Wheels/WheelPhysics.md:184), ROLLER_LINES (LUADOC/Specializations/Cultivator.md:934), PLANTED (LUADOC/Specializations/SowingMachine.md:902); one grep over the reference tree finds these twelve names and no others; state holds the member: LSI/field/FieldState.lua:27 (`groundType = FieldGroundType.NONE`), LUADOC/Field/PlowMission.md:80 (`fieldState.groundType = FieldGroundType.PLOWED`), LUADOC/Field/StonePickMission.md:244-246 (`fieldState.groundType ~= FieldGroundType.PLOWED`); conversion: LSI/field/FieldManager.lua:99, LUADOC/Specializations/WheelPhysics.md:1116 (`getTypeByValue`)
- Notes: Corrected 2026-11-29: the old entry said only NONE was confirmed. Compare `state.groundType` with the members, never with `getValueByType(...)`, which is the raw density value. Taca names the member it equals (FieldsAdapter); a member missing from that list reads as "other". The numeric values are not on disk.

### Field map position and teleport
- Signature: `field.teleportNode`, `field.posX`, `field.posZ`
- Returns: node id; world x and z of the label point
- Status: VERIFIED for the fields; UNVERIFIED for any teleport or map-focus call
- Evidence: LSI/field/Field.lua:86, :89
- Notes: No verified call to open the map at a field or move the player. Do not promise a "go to field" action. Searched again 2026-11-29: a candidate chain exists but no reference runs it end to end, so `fields.showOnMap` returns `not_supported`. Candidate: `g_gui:showGui("InGameMenu")` (FH/Commands.lua:1007, :1121, :1425, mod use), `g_inGameMenu.pageMapOverview` (AD/AutoDrive.lua:300, field read), its `.ingameMap` element (AD/AutoDrive.lua:489), `IngameMapElement:panToHotspot(hotspot)` (LUADOC/GUI/IngameMapElement.md:926-967, body on disk) with `farmland.mapHotspot` (LUADOC/Economy/Farmland.md:29, :189). Missing: how to switch the menu to the map page, and whether `pageMapOverview.ingameMap` is the element that owns `panToHotspot`. In-game check: open the map, then run `g_inGameMenu.pageMapOverview.ingameMap:panToHotspot(g_farmlandManager:getFarmlandById(id).mapHotspot)` from the console.

---

## C. Vehicles and fill levels


### g_currentMission.vehicleSystem.vehicles
- Signature: `g_currentMission.vehicleSystem.vehicles` (array); `vehicleSystem:getVehicleByUniqueId(id)`
- Returns: array of every registered vehicle and implement (all farms, pallets and horses included)
- Status: VERIFIED
- Evidence: LSI/VehicleSystem.lua:22, :79-80, :214, :264; VDT/collect/FleetExporter.lua:283-290 (walk, mod use)
- Notes: Filter it. The game's own list gate is `vehicle:getShowInVehiclesOverview()` AND `getOwnerFarmId() == farmId` AND `g_currentMission.accessHandler:canPlayerAccess(vehicle)` (VDT/collect/FleetExporter.lua:131-153). `getShowInVehiclesOverview` is `showInVehicleOverview and propertyState in {OWNED, LEASED}` (LUADOC/Vehicles/Vehicle.md:2635-2647). Contract (MISSION) equipment fails that gate: VDT adds it by hand (`propertyState == VehiclePropertyState.MISSION`, no `spec_pallet`, no `spec_rideable`). `VehiclePropertyState.MISSION` is a base constant (LUADOC/Specializations/Wearable.md:456, WorkArea.md:152, Missions/AbstractMission.md:1722); Pallet and Rideable override `getShowInVehiclesOverview` to false (VDT/collect/FleetExporter.lua:7-9). Taca's fleet list = this gate plus contract equipment, restricted to `spec_enterable ~= nil` (vehicles with a seat), in array order.

### vehicle identity: name, owner, unique id
- Signature: `vehicle:getFullName()`, `vehicle:getName()`, `vehicle:getOwnerFarmId()`, `vehicle:getUniqueId()`, `vehicle.propertyState`
- Returns: `getFullName` = brand title plus name; `getOwnerFarmId` = farm id
- Status: VERIFIED (name and owner); PARTIAL (`getUniqueId`)
- Evidence: LUADOC/Vehicles/Vehicle.md:1626-1636, :2253; VDT/collect/FleetExporter.lua:146, :166-182 (`getUniqueId` named in a comment; body not on disk)
- Notes: `uniqueId` is NIL on a multiplayer client (VDT/collect/FleetExporter.lua:166, which uses the network object id instead). A key saved with the savegame must use `uniqueId`, and nil means "cannot organise on this client". Never key on the display name.

### Motor state
- Signature: `vehicle:getIsMotorStarted()`
- Returns: boolean
- Status: VERIFIED
- Evidence: LUADOC/Specializations/Motorized.md:1239
- Notes: Implements have no motor: guard with `spec_motorized ~= nil`. `getIsAIActive` is in section A.

### FillUnit API
- Signature: `vehicle:getFillUnits()`, `getFillUnitFillLevel(i)`, `getFillUnitCapacity(i)`, `getFillUnitFillLevelPercentage(i)`, `getFillUnitFreeCapacity(i[, fillTypeIndex, farmId])`, `getFillUnitFillType(i)`, `getFillUnitLastValidFillType(i)`
- Returns: liters (numbers); `Percentage` is a FRACTION 0..1 (`fillLevel / capacity`, 0 when capacity is 0); level and capacity return nil for a bad index
- Status: VERIFIED
- Evidence: LUADOC/Specializations/FillUnit.md:1198-1203 (capacity), :1313-1318 (level), :1339-1350 (percentage), :1142, :1371, :1454, :1557, :1621; use at VDT/collect/vehicle/Motor.lua:11-45
- Notes: Check `spec_fillUnit ~= nil` first. Index is 1-based.

### Fuel level (diesel, DEF, AIR consumers)
- Signature: `vehicle:getConsumerFillUnitIndex(fillTypeIndex)`; `vehicle.spec_motorized.consumersByFillType[fillTypeIndex].fillUnitIndex`; `FillType.DIESEL`
- Returns: fill unit index or nil; read the level with the FillUnit API
- Status: VERIFIED
- Evidence: LUADOC/Specializations/Motorized.md:863-871, :2105-2162 (DIESEL at :2136); VDT/collect/vehicle/Motor.lua:54-82; AD/Utils/AutoDriveUtilFuncs.lua:193
- Notes: "Low fuel" is `percentage < threshold`; the threshold is our choice (no engine constant on disk). A nil index means "no fuel unit", not "empty".

### Damage and wear
- Signature: `vehicle:getDamageAmount()`, `vehicle:getWearTotalAmount()`, `vehicle:getRepairPrice()`, `vehicle:getDamageShowOnHud()`
- Returns: `spec_wearable.damage` and `spec_wearable.totalAmount`; fractions (VDT feeds them to a percentage mapper); range 0..1 is inferred
- Status: VERIFIED (functions); PARTIAL (the 0..1 range)
- Evidence: LUADOC/Specializations/Wearable.md:289-306, :537-553, :381-389; VDT/collect/aspects/Wearable.lua:22-23
- Notes: Guard on `spec_wearable ~= nil`. Pick our own repair threshold; `getDamageShowOnHud` body was not read.

### vehicle.isBroken is NOT wear
- Signature: `vehicle.isBroken` (boolean field)
- Returns: true only for a machine that sank in water deeper than it tolerates; one-way flag; `getIsActive()` returns false when set
- Status: VERIFIED
- Evidence: VDT/collect/aspects/Broken.lua:1-30; LUADOC/Vehicles/Vehicle.md:1733
- Notes: Use `isBroken` for "needs rescue/reset", `getDamageAmount` for "needs repair". Contradicts any plan that reads `isBroken` as worn out.

### Attached implements
- Signature: `vehicle:getAttachedImplements()` (AttacherJoints); `vehicle:getChildVehicles()` (Vehicle)
- Returns: `getAttachedImplements` = array of `{ object = implementVehicle, jointDescIndex = n, ... }`, direct children only; `getChildVehicles` = `self.childVehicles`, the whole flattened train including the root
- Status: VERIFIED
- Evidence: LUADOC/Specializations/AttacherJoints.md:1787 (getAttachedImplements), :1459 (walked with ipairs), :327-358 (addChildVehicles recurses); LUADOC/Vehicles/Vehicle.md:1441 (getChildVehicles)
- Notes: Only vehicles with AttacherJoints have `getAttachedImplements`; recurse through `implement.object` for a trailer behind a trailer. Full entry and the tool reads: control.md section B.

### Enter and leave a vehicle
- Signature: `g_localPlayer:requestToEnterVehicle(vehicle)`; `vehicle.spec_enterable` (present on every vehicle with a seat); `vehicle:getIsEnterable()`; `vehicle:getIsLeavingAllowed()`; `vehicle:doLeaveVehicle()`; `g_localPlayer:leaveVehicle()`
- Returns: nothing for the requests; booleans for the tests. `getIsEnterable` = `enterReferenceNode ~= nil and exitPoint ~= nil and not spec.isBroken and not spec.isControlled and accessHandler:canPlayerAccess(self)`. `doLeaveVehicle` returns without leaving unless `getCanLeave()` (is entered) and `getIsLeavingAllowed()`, then calls `g_localPlayer:leaveVehicle()`.
- Status: VERIFIED (requestToEnterVehicle by base call sites, body not on disk; the Enterable functions by body)
- Evidence: requestToEnterVehicle: LSI/VehicleSystem.lua:742 (the game's vehicle reload puts the player back with `g_localPlayer:requestToEnterVehicle(vehicle)`), LUADOC/Specializations/Enterable.md:1048-1052 (`Enterable:interact` calls `player:requestToEnterVehicle(self)`), LUADOC/Specializations/Rideable.md:1492; AD/Utils/AutoDriveUtilFuncs.lua:1044-1049 (MIT); FH/Commands.lua:1437-1467 (MIT, "VERIFIED 23 Jul: ... teleports the player in from anywhere"); Enterable bodies: LUADOC/Specializations/Enterable.md:238-245 (`doLeaveVehicle`), :323-327 (`getCanLeave`), :768-771 (`getIsEnterable`), :869-871 (`getIsLeavingAllowed`), registrations :2385-2411; the game's ENTER action calls `actionEventLeave` -> `doLeaveVehicle` (:141-143, :2074)
- Notes: Corrects control.md "g_localPlayer:getCurrentVehicle / requestToEnterVehicle", which calls the request UNVERIFIED (Taca cannot edit that file in this slice). The request may be asynchronous in multiplayer (VehicleEnterRequestEvent, LSI/VehicleEnterRequestEvent.lua): read back `getCurrentVehicle()` before saying "you are in". An AI worker does not make `getIsEnterable` false (no AI term), so the player can ride along. In-game check: from the console, enter a vehicle 1 km away and one a worker drives; print `g_localPlayer:getCurrentVehicle():getFullName()` after one frame.

### Fill unit roles
- Signature: `vehicle:getSowingMachineFillUnitIndex()`; `vehicle:getSprayerFillUnitIndex()`; `vehicle.spec_combine.fillUnitIndex`; `FillType.HERBICIDE`, `FillType.FERTILIZER`, `FillType.LIQUIDFERTILIZER`; `g_fillTypeManager:getFillTypeByIndex(i).title`
- Returns: fill unit indices (1-based) for the seed tank, the active spray type's tank and the grain tank; the fill type record with a display `title`
- Status: VERIFIED
- Evidence: LUADOC/Specializations/SowingMachine.md:650-652 (body), :1171 (`spec.fillUnitIndex` from XML, default 1), :1833 (registered); LUADOC/Specializations/Sprayer.md:802-808 (body: the active spray type's unit, else `spec_sprayer.fillUnitIndex`), :2076 (registered), :464-469 (the fill type constants); LUADOC/Specializations/Combine.md:229, :435-445, :968 (`spec.fillUnitIndex`; capacity can be `math.huge` on a machine with no tank); LUADOC/FillTypes/FillTypeManager.md:491-493, LUADOC/FillTypes/FillTypeDesc.md:40, :158 (`title`)
- Notes: The board warns on seed, spray (herbicide), fertiliser and a full grain tank (AttentionModel). A sprayer also spreads lime, manure and digestate; those are not reported. An empty tank reads `FillType.UNKNOWN` from `getFillUnitFillType`, so the kind of an empty sprayer comes from `getFillUnitLastValidFillType`; a sprayer that never held anything is not reported. A fertilising seeder has both a sowing unit and a sprayer unit. Capacity 0 or `math.huge` (forage harvester) has no level to show.

---

## D. Animals

### Husbandry placeables list
- Signature: `g_currentMission.placeableSystem.placeables` (an array); keep `pl.spec_husbandryAnimals ~= nil and pl.ownerFarmId == farmId`
- Returns: animal pens of the farm
- Status: VERIFIED
- Evidence: FH/Collectors.lua:664-680 (mod-verified); LUADOC/Placeables/PlaceableSystem.md:133 (`table.addElement(self.placeables, placeable)`), :173, :520-522 (base code walks it with `ipairs` and reads `placeable.ownerFarmId`)
- Notes: Corrected 2026-11-29: FH walks it with `pairs`, but it is an array and the base code uses `ipairs`, which also gives a stable order. `ownerFarmId` is a plain field.

### Placeable:getUniqueId
- Signature: `placeable:getUniqueId()`
- Returns: `self.uniqueId`, the id saved with the savegame (`#uniqueId`); nil until set
- Status: VERIFIED
- Evidence: LUADOC/Placeables/Placeable.md:797-817 (body), :917 (saved as `#uniqueId`), :1193 (constructor sets nil)
- Notes: The stable key for a pen: two pens can share a display name. Like a vehicle's, it may be nil on a multiplayer client (not checked); a pen without one is not listed.

### Husbandry counts and condition
- Signature: `pl:getName()`, `pl:getNumOfAnimals()`, `pl:getMaxNumOfAnimals()`, `pl:getGlobalProductionFactor()`, `pl:getConditionInfos()`, `pl:getFoodInfos()`, `pl:getHusbandryFillLevel(fillTypeIndex)`, `pl:getHusbandryCapacity(fillTypeIndex)`
- Returns: integers for counts; `getConditionInfos` returns an array of `{ title, value, ratio, invertedBar }` with `ratio` clamped 0..1 (water, straw, milk, pallets each add one; base returns `{}`)
- Status: VERIFIED
- Evidence: LUADOC/Specializations/PlaceableHusbandry.md:230, :247, :288, :315; LUADOC/Specializations/PlaceableHusbandryWater.md:42-62; LUADOC/Specializations/PlaceableHusbandryAnimals.md:588; FH/Collectors.lua:698-704
- Notes: `getConditionInfos` is the safest "needs attention" source: it is what the game's info box draws. Water adds no entry when `automaticWaterSupply` is true. Read `invertedBar` before judging `ratio` (high is bad when set).

### Food and water state fields
- Signature: `pl.spec_husbandryFood.fillLevels` (fillTypeIndex to liters), `.capacity`, `.litersPerHour`; `pl:getTotalFood()`, `pl:getFoodCapacity()`; `pl.spec_husbandryWater.litersPerHour`, `.automaticWaterSupply`
- Returns: liters. `litersPerHour` is LIVE and scales with herd size, so hours until empty = level / rate
- Status: VERIFIED
- Evidence: FH/Collectors.lua:706-722 ("VERIFIED: litersPerHour is LIVE"); LUADOC/Specializations/PlaceableHusbandryFood.md:224-228, :375-385
- Notes: Total food is a SUM over fill types, so a mixed ration can look full while one type is empty. Per-type detail is in `getFoodInfos` (next paragraph). Water level as the game shows it: when `not spec_husbandryWater.automaticWaterSupply`, `pl:getHusbandryFillLevel(spec.fillType) / pl:getHusbandryCapacity(spec.fillType)` (LUADOC/Specializations/PlaceableHusbandryWater.md:42-62); Taca's `waterPct` is that ratio, nil with automatic water.
- `getFoodInfos` shape (settled 2026-11-29 from LUADOC/Specializations/PlaceableHusbandryFood.md:246-277): one entry per food group of the animal type, `{ title = "<group> (<weight>%)", value = liters in that group, capacity = spec.capacity, ratio = value / capacity (0 when capacity is 0) }`. Note `capacity` is the WHOLE trough's capacity, not the group's. Taca's `foodPct` uses `getTotalFood() / getFoodCapacity()` instead: animals eat whatever is in the trough, and a group's ratio against the whole capacity is not a fill level.

---

## E. Persistence, XML, paths, time, money

### FSBaseMission.saveSavegame hook
- Signature: `FSBaseMission.saveSavegame = Utils.appendedFunction(FSBaseMission.saveSavegame, MyMod.save)`
- Returns: nothing; runs after the game's own save
- Status: VERIFIED
- Evidence: TL/main.lua:64 (server-only guard at :75, `getIsServer()`); AD/AutoDrive.lua:239-240 (FS22-era line commented out "Fix for 1.5"; AutoDrive now prepends to `ItemSystem.save` instead, `g_server ~= nil` guard at :557)
- Notes: Two working variants exist, and AutoDrive abandoned the FSBaseMission hook for a stated reason. If the TL hook does not fire in game, fall back to `ItemSystem.save` with `Utils.prependedFunction`. Which one fires in FS25 is UNVERIFIED without running the game. Save only on the server.
- Used by `StorageAdapter.onGameSave`: the `FSBaseMission.saveSavegame` append is installed through `engine.hooks` (undone by `restoreAll`), once, however many listeners register, and the listeners run only when `mission:getIsServer()` is true. The `ItemSystem.save` prepend is NOT installed alongside it: the two would fire on the same save and run every listener twice, and nothing on disk lets the adapter tell which one the game ran. It stays the in-game alternative.

### Savegame directory
- Signature: `g_currentMission.missionInfo.savegameDirectory`; fallback `getUserProfileAppPath() .. "savegame" .. missionInfo.savegameIndex`
- Returns: folder path string, may be nil (a new unsaved game), so build the fallback
- Status: VERIFIED
- Evidence: TL/main.lua:77-82, :109-113; AD/Manager/UserDataManager.lua:36, :94; AD/XML.lua:55-64
- Notes: Append "/" yourself. Store one file per mod in this folder (name it with the mod prefix, e.g. `taca.xml`). The fallback has no separator between the profile path and "savegame": `getUserProfileAppPath() .. "savegame" .. savegameIndex` (autoDrive XML.lua:59-68). TL/main.lua:77-82 concatenates "/" before its nil check, which can never be nil: do not copy that. `StorageAdapter` trims a trailing slash, then appends `/taca.xml`; with neither a directory nor a numeric `savegameIndex` it reports `not_found` and writes nothing.

### Older XML globals (createXMLFile family)
- Signature: `createXMLFile(key, path, rootName)`, `loadXMLFile(key, path)`, `saveXMLFile(handle)`, `setXMLString/setXMLInt(handle, "path#attr", v)`, `getXMLString/getXMLInt(handle, "path#attr")`, `fileExists(path)`
- Returns: integer handle (0 or nil on failure)
- Status: VERIFIED
- Evidence: TL/main.lua:84-102, :117-143; ENGDOC/XML/createXMLFile.md, loadXMLFile.md, saveXMLFile.md
- Notes: Needs `delete(handle)` to free (verify: not seen in TL). Prefer the XMLFile class below.

### XMLFile class (preferred)
- Signature: `XMLFile.create(name, path, rootName[, schema])`, `XMLFile.load(name, path[, schema])`, `XMLFile.loadIfExists(name, path[, schema])`; `xml:setInt/setFloat/setString/setBool(path, value)`, `xml:getInt/getFloat/getString(path[, default])`, `xml:save()`, `xml:delete()`
- Returns: XMLFile or nil
- Status: VERIFIED
- Evidence: LUADOC/AI/AISystem.md:1733-1752 (create, setFloat, save, delete) and :1231-1262 (load, getFloat, delete); AdditionalInputs (additionalInputs/AI.lua:54-80: create, setInt, setString, save, delete; load, getInt, getString with default); FH/Transport.lua:317 (`loadIfExists`)
- Notes: Always `delete()` after use. Path syntax is `root.child#attr`. The element-iteration call (`xml:iterate`) was NOT confirmed on disk: UNVERIFIED, so write lists as indexed keys (`taca.fleet.group(0)#name`) and read by counting until nil, after checking in game.
- Used by `StorageAdapter` with no schema argument (as AISystem and AdditionalInputs do), and only `create`, `loadIfExists`, `setString`, `getString`, `save`, `delete`: every value is stored as an attribute string, so the typed getters and setters are not relied on. `XMLFile.create` and `loadIfExists` are called with a dot (they are class functions), so they go through `Taca.Safe.call`, not `engine:call`. A getter with no default returns nil for a missing attribute (AISystem.md:1231-1262; farmhand Transport.lua:281). Index base is 0 (`route(0)` ... : autoDrive RoutesManager.lua:49, :183; XML.lua:407). Whether `setString` and `getString` keep newlines, tabs and leading or trailing spaces inside an attribute is UNVERIFIED (open items).

#### Taca file layouts (saved-data identifiers: fixed once a build ships)
- `<savegame folder>/taca.xml`: root `taca` with attributes `version` ("1") and `type` ("t" map or "a" array), then `taca.node(0)`, `taca.node(1)`, ... Each node has `type` (`s` string, `n` number, `b` boolean, `t` map table, `a` array table), `key` (absent in array tables), `kt` ("n" only when the key is a number) and, for scalars, `value` (numbers with up to 17 significant digits, booleans `true`/`false`). Tables nest as `taca.node(0).node(1)`. Read back by counting nodes until one has no `type`.
- `modSettings/FS25_Taca/settings.xml`: the same layout with root `settings`, one scalar node per setting; the key (for example `ui.scalePct`) is the `key` attribute value, never an element name.
- `modSettings/FS25_Taca/diag/<name>`: plain text from `io.open(path, "w")`; `<name>` is limited to `[A-Za-z0-9._-]`, has no leading dot and at most 80 characters.

### Writable locations and the Lua sandbox
- Signature: `getUserProfileAppPath() .. "modSettings/FS25_<Mod>/"`; `createFolder(path)`
- Returns: profile path string (ends in "/") ; createFolder returns nothing relied on
- Status: VERIFIED for the profile path and `createFolder`; UNVERIFIED for `g_modSettingsDirectory`
- Evidence: additionalInputs/AI.lua:40; AD/Manager/RoutesManager.lua:22-29 (`createFolder` chain); FH/Transport.lua:28-33
- Notes: `StorageAdapter.settingsPath()` creates `modSettings/` and `modSettings/FS25_Taca/` (one `createFolder` each, once per run, parent first as autoDrive RoutesManager.lua:22-29 does) and `diag/` before the first diagnostics write. `g_modSettingsDirectory` was not found anywhere on disk: do not use it. `io.open(path, "w")` works for writing (FH/Transport.lua:133, :200), but the sandbox cannot read with `io.open(.., "r")`: read through the engine XML API only (FH/Transport.lua:316). Save data lives in the savegame folder, not modSettings (modSettings is for global user options).

### Game time
- Signature: `g_currentMission.environment` fields `currentDay`, `currentMonotonicDay`, `currentHour`, `currentMinute`, `dayTime`, `currentPeriod`, `currentDayInPeriod`, `daysPerPeriod`; `g_currentMission.time` (ms); `getDate("%Y/%m/%d %H:%M")`
- Returns: numbers; `getDate` returns a REAL-WORLD clock string
- Status: VERIFIED
- Evidence: FH/EdgeCollectors.lua:118-134 (header says verified in game, 22 Oct); VDT/mapper/ValueMapper.lua:143-153; LUADOC/Player/PlayerSystem.md:497 (`getDate`)
- Notes: CONTRADICTS RESEARCH.md if it says `getDate` does not exist: it exists but is wall-clock time. Use `currentMonotonicDay` for "days since" (it is the counter FH reads; its wrap behaviour was not checked). Do not use `getDate` for game logic.

### Money calls we must never make
- Signature: `g_currentMission:addMoney(amount, farmId, MoneyType.X, true)`; `Farm:changeBalance(...)`; `vehicle:repairVehicle()`; `vehicle:setDamageAmount(a, force)`; `vehicle:addDamageAmount(a, force)`; `vehicle:addFillUnitFillLevel(farmId, i, delta, fillTypeIndex, toolType, pos)`; `AISystem:startJob(job, farmId)`; `MissionManager:startMission(mission, farmId, spawnVehicles)`
- Returns: n/a
- Status: VERIFIED (that these exist and change state)
- Evidence: LUADOC/Specializations/Wearable.md:96, :1125, :1191; LUADOC/Specializations/FillUnit.md:356; LUADOC/Missions/MissionManager.md:1525; LSI/ai/AISystem.lua:447 (`startJob`); LSI/ai/jobs/AIJob.lua:168-188 (`addMoney(..., MoneyType.AI)`); VDT/command/FinanceControl.lua:20 ("Farm:changeBalance"; the engine does not check overdraw)
- Notes: The Farm Board is read-only except for the saved layout. The only action that spends money is starting an AI job (wages accrue per ms). Any "repair", "refuel" or "start job" button must be a deliberate, confirmed user action, and is out of scope for this verification.

---

## Open items

Every UNVERIFIED or PARTIAL entry above, with the in-game check that would settle it.

| Item | Why open | In-game check |
|---|---|---|
| `g_fieldManager:getFields()` | Body not on disk; `fields` array verified | `print(#g_fieldManager:getFields(), #g_fieldManager.fields)` in the console |
| Field:getId, getFarmland, getAreaHa, getName | Call sites only | Print each for field 1 |
| Freshness of `field:getFieldState()` (the fresh `FieldState.new():update` is settled) | Refresh rate unknown | Sow a field, compare cached state versus `FieldState.new():update` after a minute |
| Cost of one `FieldState:update` (spike S7) | Not on disk | Time `fields.scan` over every owned field with the board open during field work; compare with D13 |
| fieldGroundSystem max values (roller, stubble) | Spray, plough, lime settled from base code | Print `getMaxValue(FieldDensityMap.ROLLER_LEVEL)` |
| weedSystem:getFieldInfoStates | pcall-guarded use only | Print the table on a weedy field |
| Map focus or teleport call | Candidate chain only (see "Field map position and teleport") | Open the map, run the `panToHotspot` line from that entry |
| `g_modIsLoaded.FS25_precisionFarming` name | One MIT mod only | `print(g_modIsLoaded.FS25_precisionFarming)` with Precision Farming on |
| `getUniqueId` body, nil on MP client | Comment only | Print on host and on a client |
| vehicle damage and wear range 0..1 | Inferred | Print on a damaged tractor |
| `requestToEnterVehicle` timing | Base call sites only; body not on disk | Enter a vehicle 1 km away from the console; print `getCurrentVehicle()` after one frame |
| Sprayer kind when it never held anything | `getFillUnitLastValidFillType` then UNKNOWN: not reported | Buy a new sprayer, print its fill units |
| Stop-reason classes mapped to "unknown" (PALLETS_FULL, NO_PALLETS_LOADED, UNLOADINGSTATION_FULL, FIELD_NOT_OWNED, NO_FIELD_FOUND, COULD_NOT_PREPARE, IMPLEMENT_WRONG_WAY, the vine and station classes) | No raise site or English text on disk to name them with confidence | Log class name and `getMessage(job)` text when each occurs; re-map in AiAdapter.REASONS |
| Remote field start (spike S8) | Three links missing (see "Send a vehicle to a field point, then work") | The console run described in that entry, twice |
| `xml:iterate` and list-reading pattern | Not on disk | Write three indexed items, read them back |
| FSBaseMission.saveSavegame hook firing in FS25 | TL uses it; AD abandoned it | Log inside the hook, press Save |
| `g_modSettingsDirectory` | Not on disk | Print it; use `getUserProfileAppPath()` meanwhile |
| `delete(handle)` after createXMLFile | Not seen in TL | Prefer XMLFile class instead |
| Attribute whitespace and newlines through `setString`/`getString` | Not on disk; strict XML turns a newline in an attribute into a space on read | Save `{ s = "a
b  c " }`, reload, compare |
| Missing-attribute read logging | `getString` on a node that is not there may log a warning | Load a file with one node and read the log for XML warnings |
| `XMLFile.create` into a folder created a moment before | `createFolder` is not shown to be synchronous | Save settings on a fresh profile, check the file exists |
| Empty-string attribute (`value=""`) | The reader treats a missing `value` as "" in case the engine drops it | Save `{ s = "" }`, reload |
| Items still UNVERIFIED from section A (see their entries) | Marked in place | See each entry's Notes |

Section A items still open (each entry's Notes names the gap; settle all in one session with `print` calls and one AI job started and stopped by hand):
- `AISystem:getIsPositionReachable`, `Vehicle:getJob` / `getLastJob`: body not on disk. Check: print on a vehicle with and without a running job.
- `g_messageCenter:subscribe`, `unsubscribe`, `unsubscribeAll`: signature by usage only. Check: subscribe to `AI_JOB_STARTED`, start a job, confirm the callback arguments.
- `MessageType.AI_VEHICLE_STATE_CHANGE`: payload unconfirmed. Check: log the arguments.
- `MessageType.VEHICLE_PLAYER_ENTERED` / `VEHICLE_PLAYER_LEFT`: not found on disk (UNVERIFIED). Check: `print(MessageType.VEHICLE_PLAYER_ENTERED)`; otherwise poll the controlled vehicle.
- AIMessage error versus success, `getMessage` / `getI18NText`, stop-reason origins, `stopCurrentAIJob`, field-work drive-to behaviour, `getCurrentHelper`: partial (class identification by registry is now VERIFIED). Check: stop a job by each route (user, fuel out, wage out, blocked, empty seeder, full grain tank, finished) and log the registry name AiAdapter reads and the message text; this is spike S6.
