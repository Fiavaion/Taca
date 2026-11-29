# Engine ledger: CONTROL area (FS25 Lua API)

Evidence paths are relative to `.scratch/reference/`. Luadoc = `communityLuadoc/docs/script/`. Only names, signatures, constants and one-line techniques are recorded (no GPL code copied). Nothing was run in game; VERIFIED means a definition or a working call site exists in the reference sources.

## A. Driving

### Drivable:setSteeringInput
- Signature: `vehicle:setSteeringInput(inputValue, isAnalog, deviceCategory)`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:2124; mouseSteering/src/specializations/MouseSteeringVehicle.lua:856-896
- Notes: `lastInputValues.axisSteer` is zeroed every `Drivable:onUpdate` (Drivable.md:1284, ~1457), so call it EVERY frame. mouseSteering passes `InputDevice.CATEGORY.WHEEL`.

### Steering assist cancel on manual input
- Signature: `AIAutomaticSteering:setSteeringInput` override
- Returns: n/a
- Status: PARTIAL
- Evidence: communityLuadoc/docs/script/Specializations/AIAutomaticSteering.md:1438
- Notes: Reading (keyboard/mouse category cancels assist; other categories cancel on value jump >0.1 after 2.5 s) is inferred from garbled indentation. Hold a constant value with WHEEL category.

### Drivable:setAccelerationPedalInput / setBrakePedalInput
- Signature: `setAccelerationPedalInput(inputValue)`, `setBrakePedalInput(inputValue)`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:1938, 1966
- Notes: Also reset each frame. An unpowered vehicle forces handbrake (Drivable.md:~1450).

### Drivable:setCruiseControlState / setCruiseControlMaxSpeed
- Signature: `setCruiseControlState(state, noEventSend)`, `setCruiseControlMaxSpeed(speed, speedReverse)`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:2055, 1997; vdTelemetry/vdTelemetry/spec/CruiseControl_spec.lua:19-21
- Notes: Speeds km/h. State constants OFF/ACTIVE/FULL = 0/1/2 only seen in a test stub, so the constants are PARTIAL.

### Drivable:updateVehiclePhysics
- Signature: `updateVehiclePhysics(axisForward, axisSide, doHandbrake, dt)`
- Returns: nothing (server-side physics)
- Status: PARTIAL
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:2338; autoDrive/scripts/Modules/TrainModule.lua:136
- Notes: Luadoc header lists 6 args (stale); body and AutoDrive use 4. Prefer the setXInput path.

### Drivable:setTargetSpeedAndDirection
- Signature: see luadoc
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:2152
- Notes: Alternative cruise-like drive path; no reference input mod uses it.

### Vehicle:getLastSpeed / getSpeedLimit / getRawSpeedLimit
- Signature: `getLastSpeed(useAttacherVehicleSpeed)`, `getSpeedLimit(onlyIfWorking)`, `getRawSpeedLimit()`
- Returns: km/h numbers
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Vehicles/Vehicle.md:2168, 3098, 2439
- Notes: Motor max speeds elsewhere are m/s.

### Motorized motor state
- Signature: `spec_motorized.motorState`; `startMotor()/stopMotor()`
- Returns: enum
- Status: PARTIAL
- Evidence: vdTelemetry/vdTelemetry/src/mapper/ValueMapper.lua; communityLuadoc/docs/script/Specializations/Motorized.md:445, 829
- Notes: OFF/IGNITION/STARTING/ON = 1/2/3/4 only from a mapper, not an engine definition.

### Motorized.actionEventDirectionChange / ReverseDriving
- Signature: `(self, actionName, inputValue, callbackState, isAnalog)`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Motorized.md:177; Specializations/ReverseDriving.md:61
- Notes: Direction change is an action callback, so raise it through the action route.

## B. Implements

### Vehicle selection
- Signature: `getSelectedVehicle()`, `getSelectedObject()`, `setSelectedVehicle(vehicle, subSelectionIndex, ignoreActionEventUpdate)`, `getRootVehicle()`, `getChildVehicles()`
- Returns: vehicle / object tables
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Vehicles/Vehicle.md:2600, 2578, 6884, 2561, 1441; farmhand/scripts/Commands.lua:246-358
- Notes: `Vehicle.actionEventToggleSelection` at Vehicle.md:233 cycles selection.

### Lower / raise (AttacherJoints)
- Signature: `setLoweredAll(doLowering, jointDescIndex)` and per-joint lowering via AttacherJoints
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/AttacherJoints.md:177-293, 3137; farmhand/scripts/Commands.lua:735-841
- Notes: Needs an attached implement; `needsLowering="false"` makes it a no-op; combine headers need the action route.

### Fold (Foldable)
- Signature: `setFoldState(direction, moveToMiddle)`, `getIsFoldAllowed`, `getFoldAnimTime`
- Returns: varies
- Status: PARTIAL
- Evidence: communityLuadoc/docs/script/Specializations/Foldable.md:296, 1149, 1736; farmhand/scripts/Commands.lua:2640-2900
- Notes: Re-read exact signatures from luadoc before coding; direction tricks per implement.

### Turn on / off (TurnOnVehicle)
- Signature: `setIsTurnedOn(isTurnedOn, noEventSend)`, `getIsTurnedOn()`
- Returns: bool for getter
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/TurnOnVehicle.md:489, 565, 735
- Notes: Combine header and pickups follow their own action routes.

### Pipe / Cover / Discharge / Trailer tipping
- Signature: `setPipeState`, `setCoverState`, `setDischargeState`, `startTipping/stopTipping`
- Returns: nothing
- Status: PARTIAL
- Evidence: communityLuadoc/docs/script/Specializations/Pipe.md:141, 283; Cover.md:62, 910; Dischargeable.md:1061, 2987; Trailer.md:730, 1942; vdTelemetry/vdTelemetry/src/command/PipeCoverControl.lua, TrailerControl.lua
- Notes: Enum values (tip states 0-3, discharge 0/1/2) only from mappers.

### Lights
- Signature: `setLightsTypesMask(mask, force, playSound)`, `setBeaconLightsVisibility`, `setTurnLightState`
- Returns: nothing
- Status: PARTIAL
- Evidence: communityLuadoc/docs/script/Specializations/Lights.md:675, 1963, 2609, 2752, 2877, 3009; vdTelemetry/vdTelemetry/src/command/LightControl.lua
- Notes: Argument lists were not rechecked per function.

## C. Raising game input actions

### Dispatch via g_inputBinding.events
- Signature: find event by action name, call `callback(target, actionName, 1[, 0], callbackState, false)`
- Returns: n/a
- Status: VERIFIED
- Evidence: farmhand/scripts/Commands.lua:34-48, 160-199
- Notes: Toggles are press-only. Some actions (INCREASE_TIMESCALE) have no callback.

### TOGGLE_AI
- Signature: `AIModeSelection.actionEventToggleAIState(self, actionName, inputValue, callbackState, isAnalog, isMouse, deviceCategory, binding, isReset)`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/AIModeSelection.md:58, 735; AIAutomaticSteering.md:191, 250
- Notes: Tap = press then release; hold opens a dialog. Call `setAIAutomaticSteeringEnabled(bool)` directly instead; state in `spec_aiAutomaticSteering.steeringEnabled`.

### Time scale / pause
- Signature: `g_currentMission:setTimeScale(n)`, `missionInfo.timeScale`
- Returns: nothing
- Status: PARTIAL
- Evidence: farmhand/scripts/Commands.lua:849-930, 1331-1394
- Notes: Host-only. The Farmhand pause path is dead (contradicts the RESEARCH.md claim).

## D. Input registration

### g_inputBinding:registerActionEvent
- Signature: `registerActionEvent(actionName, target, callback, triggerUp, triggerDown, triggerAlways, startActive, callbackState, disableConflictingBindings)`
- Returns: success, eventId
- Status: PARTIAL
- Evidence: vdTelemetry/fsTypes/Vehicle.lua:50; taskList/main.lua:1038-1049
- Notes: Full parameter order taken from a type stub, not a luadoc page.

### Vehicle:addActionEvent / addPoweredActionEvent
- Signature: see vdTelemetry/fsTypes/Vehicle.lua:50
- Returns: success, eventId
- Status: VERIFIED
- Evidence: fs25skill/skill/fs25-modding-skill/references/lua-source-index/Vehicle.lua:2615-2670; communityLuadoc/docs/script/Vehicles/Vehicle.md:5954 (removeActionEvents)
- Notes: Use inside `onRegisterActionEvents(isActiveForInput, isActiveForInputIgnoreSelection)`.

### Global on-foot actions
- Signature: override `PlayerInputComponent.registerGlobalPlayerActionEvents`
- Returns: n/a
- Status: VERIFIED
- Evidence: courseplay/Courseplay.lua:~136-150; taskList/main.lua:1038-1049
- Notes: Contexts: `Vehicle.INPUT_CONTEXT_NAME`, `PlayerInputComponent.INPUT_CONTEXT_NAME`.

### modDesc binding syntax, mouse buttons
- Signature: `<actions>/<inputBinding>` with `MOUSE_BUTTON_*`
- Returns: n/a
- Status: PARTIAL
- Evidence: mouseSteering/modDesc.xml:231-262; vehicleExplorer and additionalInputs modDesc
- Notes: X1 appears in a binding; X2 not found anywhere. Lua constants `Input.MOUSE_BUTTON_WHEEL_UP/DOWN` seen (mouseSteering/src/misc/MouseSteeringInputController.lua:88-90).

## E. Camera

### VehicleCamera look handlers
- Signature: `VehicleCamera.actionEventLookLeftRight(self, actionName, inputValue, callbackState, isAnalog, isMouse)`, `actionEventLookUpDown`, `zoomSmoothly(offset)`
- Returns: nothing
- Status: VERIFIED
- Evidence: fs25skill/skill/fs25-modding-skill/references/lua-source-index/VehicleCamera.lua:388, 739-741, 874-939; mouseSteering/src/misc/VehicleCameraExtension.lua:85-124
- Notes: Callback is captured at camera activation, so overwrite class functions at mission-finished before first activation.

### Camera reset / look behind
- Signature: `VehicleCamera:resetCamera()`; or set `rotY = origRotY - math.pi`
- Returns: nothing
- Status: PARTIAL
- Evidence: VehicleCamera.lua:939; mouseSteering/src/misc/MouseSteeringCameraRotation.lua:461-483
- Notes: No base-game reset/look-behind InputAction found.

### Enterable camera switching
- Signature: `Enterable:setActiveCameraIndex(index)`, `getActiveCamera()`, `actionEventCameraSwitch(...)`
- Returns: camera table
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Enterable.md:2658, 260, 112
- Notes: none

## F. Player on foot

### PlayerInputComponent move handlers
- Signature: `onInputMoveForward(_, inputValue)`, `onInputMoveSide(_, inputValue)`, `resetState()`, `update(dt)`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Player/PlayerInputComponent.md:587, 634, 842, 740; StateMachine/PlayerOnFootStateMachine.md:198
- Notes: Forward is `moveForward = moveForward - inputValue`; `resetState()` zeroes at frame end, so held-forward must be injected each frame before `update`.

### Move player from code
- Signature: `PlayerMover:moveHorizontally(x, z)`, `PlayerMover:teleportTo(x, y, z, setNodeTranslation, noEventSend)`
- Returns: nothing
- Status: PARTIAL
- Evidence: communityLuadoc/docs/script/Player/PlayerMover.md:228, 536; Triggers/ShopTrigger.md:158
- Notes: teleportTo has a call site; no mod drives on-foot walking from code.

### g_localPlayer:getCurrentVehicle / requestToEnterVehicle
- Signature: `g_localPlayer:getCurrentVehicle()`
- Returns: vehicle or nil
- Status: PARTIAL
- Evidence: mouseSteering/src/misc/MouseSteeringInputController.lua:103
- Notes: Usage only; the Player luadoc has no definition. `requestToEnterVehicle` is UNVERIFIED.

## Open items
- AIAutomaticSteering cancel rule: confirm in game that WHEEL-category constant steering keeps GPS assist on.
- Cruise constants, MotorState, tip/discharge enums: print the values in game.
- Foldable, Pipe, Cover, Lights signatures: re-read exact argument lists before coding.
- registerActionEvent parameter order: confirm in game or from an official source.
- MOUSE_BUTTON_X2 binding name and Lua constants for X1/X2.
- Camera reset / look-behind: test `resetCamera()` in game.
- On-foot hold-forward injection and `requestToEnterVehicle`: no reference; test in game.
- Time scale and pause: test `setTimeScale` in multiplayer and single player.
- `updateVehiclePhysics` argument count: confirm.
