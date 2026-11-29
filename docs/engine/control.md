# Engine ledger: CONTROL area (FS25 Lua API)

Evidence paths are relative to `.scratch/reference/`. Luadoc = `communityLuadoc/docs/script/`. Only names, signatures, constants and one-line techniques are recorded (no GPL code copied). Nothing was run in game; VERIFIED means a definition or a working call site exists in the reference sources.

## A. Driving

### Drivable:setSteeringInput
- Signature: `vehicle:setSteeringInput(inputValue, isAnalog, deviceCategory)`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:2106 (body), :1328 (onUpdate reads `lastInputValues.axisSteer`), :1459 (zeroes it after use), :1626 (the game's own gyroscope steering calls `self:setSteeringInput(value, true, InputDevice.CATEGORY.WHEEL)` once per frame); mouseSteering/src/specializations/MouseSteeringVehicle.lua:856-896
- Notes: A value written between two vehicle updates is used exactly once, then zeroed, so call it EVERY frame. Whether the mod update runs before or after the vehicle update does not matter: either way each written value is read by the next vehicle update. Taca calls it directly from its update (VehicleAdapter `setSteer`), no hook. Pass `InputDevice.CATEGORY.WHEEL`, never KEYBOARD_MOUSE (see the next entry).

### Steering assist cancel on manual input
- Signature: `AIAutomaticSteering:setSteeringInput` override
- Returns: n/a
- Status: VERIFIED (reading of a decompiled body; behaviour not seen in game)
- Evidence: communityLuadoc/docs/script/Specializations/AIAutomaticSteering.md:1438
- Notes: Input of category KEYBOARD_MOUSE cancels the assist at once; any other category cancels it only when the value jumps by more than 0.1, and only after the assist has been on 2.5 s. A smooth WHEEL-category value (mouse steering filtered by Taca) therefore keeps the assist on unless the player jerks the mouse. In-game check: switch the assist on, move the mouse slowly, see that it stays on.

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
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:2036, 1978; :2345-2352 (updateVehiclePhysics); vdTelemetry/vdTelemetry/spec/CruiseControl_spec.lua:19-21
- Notes: Speeds km/h. `speedReverse` is applied only when `speed` is not nil. Cruise always drives in the current gear direction with full acceleration (updateVehiclePhysics forces acceleration = 1 while cruise is on), and any non-zero `axisForward` (the player's pedal) switches cruise off: this is how the player's pedal keeps priority over a Taca speed. Constants: next entry.

### Drivable cruise control state constants
- Signature: `Drivable.CRUISECONTROL_STATE_OFF`, `CRUISECONTROL_STATE_ACTIVE`, `CRUISECONTROL_STATE_FULL`
- Returns: numbers
- Status: VERIFIED (names); PARTIAL (values 0/1/2, seen only in a test stub)
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:348, 383-385, 432, 863; vdTelemetry/vdTelemetry/spec/CruiseControl_spec.lua:19-21
- Notes: Taca reads the constants by name at call time (`Drivable[name]`) and never hard-codes the numbers, so a different value does not break it; a missing constant gives `not_supported`.

### Drivable cruise control read-back
- Signature: `getCruiseControlState()`, `getCruiseControlSpeed()`, `getCruiseControlMaxSpeed()`
- Returns: state constant; km/h; km/h
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:441, 419 (returns the max speed while state is FULL), 402
- Notes: Read for the snapshot (`cruiseOn`, `cruiseKph`, `maxKph`).

### Drivable:brakeToStop
- Signature: `vehicle:brakeToStop()`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:266-279 (sets `spec.brakeToStop = true`), :1299-1305 (onUpdate brakes until under 1 km/h, then clears the flag), :1835 (registered)
- Notes: Used for stop and for a zero target speed, after cruise is switched off. It is not re-asserted once the vehicle stands: on a slope the vehicle may roll after the flag clears (Open items).

### Drivable:updateVehiclePhysics
- Signature: `updateVehiclePhysics(axisForward, axisSide, doHandbrake, dt)`
- Returns: nothing (server-side physics)
- Status: PARTIAL
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:2338; autoDrive/scripts/Modules/TrainModule.lua:136
- Notes: Luadoc header lists 6 args (stale); body and AutoDrive use 4. Prefer the setXInput path.

### Drivable:setTargetSpeedAndDirection
- Signature: `setTargetSpeedAndDirection(speed, direction)`; `speed` is a fraction 0..1 of the motor's maximum speed in that direction
- Returns: nothing
- Status: VERIFIED (body); PARTIAL (driving backwards with it, no reference mod uses it)
- Evidence: communityLuadoc/docs/script/Specializations/Drivable.md:2135; fs25skill/skill/fs25-modding-skill/references/lua-source-index/VehicleMotor.lua:937 (`getMaximumBackwardSpeed`, m/s)
- Notes: Stored in `lastInputValues.targetSpeed` / `targetDirection`; `setAccelerationPedalInput` and `setBrakePedalInput` clear it, so the player's pedal takes over. Taca uses it only to reverse with an automatic transmission (`direction = -1`, fraction = kph / (max backward m/s × 3.6), clamped to 1), and clears it with `setAccelerationPedalInput(0)` before using cruise. In-game check: automatic tractor, ask for reverse at 5 km/h, see it reverse at about that speed.

### Vehicle:getLastSpeed / getSpeedLimit / getRawSpeedLimit
- Signature: `getLastSpeed(useAttacherVehicleSpeed)`, `getSpeedLimit(onlyIfWorking)`, `getRawSpeedLimit()`
- Returns: km/h numbers
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Vehicles/Vehicle.md:2168, 3098, 2439
- Notes: Motor max speeds elsewhere are m/s.

### Motorized motor state
- Signature: `vehicle:getMotorState()`; `MotorState.OFF / IGNITION / STARTING / ON`; `startMotor(noEventSend)`, `stopMotor(noEventSend)`; `getCanMotorRun()`
- Returns: MotorState value; nothing; boolean
- Status: VERIFIED (calls, bodies, constant names); PARTIAL (numeric values 1/2/3/4, from a mapper only)
- Evidence: communityLuadoc/docs/script/Specializations/Motorized.md:287-288, 318-319, 349-350 (getMotorState compared with MotorState names), 818 (getCanMotorRun), 5215 (startMotor body), 5243 (stopMotor body); vdTelemetry/vdTelemetry/src/mapper/ValueMapper.lua
- Notes: Taca compares with the constants by name and treats STARTING as on. It calls `startMotor` only when `getCanMotorRun()` is true (else `blocked`). The game also starts the motor by itself when the player accelerates, if that setting is on (Motorized.md:4420).

### Motorized.actionEventDirectionChange / ReverseDriving
- Signature: `(self, actionName, inputValue, callbackState, isAnalog)`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Motorized.md:177, 3818-3823 (DIRECTION_CHANGE, DIRECTION_CHANGE_POS and DIRECTION_CHANGE_NEG are registered only when manual direction change is active); Specializations/ReverseDriving.md:61
- Notes: Direction change is an action callback, so raise it through the action route. Taca raises DIRECTION_CHANGE (toggle) or the _POS / _NEG form (set a direction) only on a manual transmission. Whether the gear direction reads back on the same frame in single player is not shown (Open items).

### Motorized:getIsManualDirectionChangeActive
- Signature: `vehicle:getIsManualDirectionChangeActive()`
- Returns: boolean
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Motorized.md:1144
- Notes: Chooses between the manual route (direction actions plus cruise with `speedReverse`) and the automatic route (`setTargetSpeedAndDirection`) for reverse.

### VehicleMotor:getDrivingDirection
- Signature: `vehicle:getMotor():getDrivingDirection()`
- Returns: 1, -1 or 0
- Status: VERIFIED
- Evidence: fs25skill/skill/fs25-modding-skill/references/lua-source-index/VehicleMotor.lua:690-699 (manual: the gear direction; automatic: the moving direction above 0.95 km/h, else 0), :605, :670 (game call sites)
- Notes: Read for the snapshot `direction`; when it is 0 (automatic, standing) Taca reports the last direction it asked for, else 1.

### VehicleMotor:getMaximumBackwardSpeed
- Signature: `vehicle:getMotor():getMaximumBackwardSpeed()`
- Returns: m/s
- Status: VERIFIED
- Evidence: fs25skill/skill/fs25-modding-skill/references/lua-source-index/VehicleMotor.lua:937, :1163 (the game multiplies it by 3.6 for km/h)
- Notes: Used only to turn a km/h reverse target into the fraction `setTargetSpeedAndDirection` takes.

## B. Implements

Luadoc paths below are relative to `communityLuadoc/docs/script/Specializations/` unless they start with `Vehicles/`. Line numbers point at the `function` line of the decompiled body. Used by `FS25_Taca/src/engine/ToolAdapter.lua`; every call goes through `engine:call` (or a guarded call of a class function), so a missing function degrades to `not_supported`.

### AttacherJoints:getAttachedImplements
- Signature: `vehicle:getAttachedImplements()`
- Returns: `spec_attacherJoints.attachedImplements`, an array of `{ object = implementVehicle, jointDescIndex = n, ... }`
- Status: VERIFIED
- Evidence: AttacherJoints.md:1787; walked with `ipairs` by AttacherJoints.md:1459 (detachImplementByObject); recursion through `implement.object` at AttacherJoints.md:7466 (updateVehiclesInAttachRange)
- Notes: Only vehicles with AttacherJoints have it. An implement that pulls another (trailer behind trailer) has its own list, so walk depth first. `getChildVehicles()` (Vehicles/Vehicle.md:1441) returns the root's whole flattened tree including the root; not used.

### Root vehicle as a tool
- Signature: n/a (adapter decision)
- Returns: n/a
- Status: VERIFIED (that the capabilities live on the driven vehicle)
- Evidence: Pipe on the combine itself (Combine.md and Pipe.md: `spec_pipe` on the vehicle with `spec_combine`); TurnOnVehicle on the combine, header `turnedOnByAttacherVehicle` (TurnOnVehicle.md:565); Farmhand `candidates()` lists the vehicle before its implements for turn-on, pipe, fold (farmhand/scripts/Commands.lua:948-960)
- Notes: The driven vehicle is listed first in `tools` when it can lower (own pickup or fold-middle), fold, turn on, tip, has a pipe or a cover. Its `id` is then the vehicle's own id. A plain tractor is never listed. `detachSelected` on it says `not_supported`.

### Vehicle selection
- Signature: `vehicle:getSelectedVehicle()`, `vehicle:getSelectedObject()`, `getRootVehicle()`
- Returns: the selected vehicle (root or implement) or nil; `getSelectedObject` returns `rootVehicle.currentSelection.object` (a `selectionObject` whose `.vehicle` is the vehicle)
- Status: VERIFIED
- Evidence: Vehicles/Vehicle.md:2600, 2578, 2561; farmhand/scripts/Commands.lua:246-358
- Notes: The game's lower key treats a lone implement as the target when the root itself is selected (AttacherJoints.md:3373 handleLowerImplementEvent); Taca follows the same rule for `target = nil` and the `selected` flag.

### Vehicle.actionEventToggleSelection
- Signature: `Vehicle.actionEventToggleSelection(rootVehicle, actionName, inputValue, callbackState, isAnalog)` (class function, `self` passed explicitly)
- Returns: nothing; steps `currentSelection` to the next sub-selection or the next of `selectableObjects`, wrapping, then `setSelectedObject`
- Status: VERIFIED
- Evidence: Vehicles/Vehicle.md:233; registered for `InputAction.SWITCH_IMPLEMENT` at Vehicles/Vehicle.md:5435
- Notes: Called directly on the controlled vehicle (`tool.selectNext`). The cycle includes the driven vehicle itself and sub-selections, exactly as the game's key: one press may land on the tractor, so the next tool can take two presses.

### Attacher joint lookups
- Signature: `implement:getAttacherVehicle()`, `implement:getActiveInputAttacherJoint()`, `attacher:getAttacherJointIndexFromObject(implement)`, `attacher:getAttacherJointDescFromObject(implement)`, `attacher:getJointMoveDown(jointDescIndex)`, `attacher:setJointMoveDown(jointDescIndex, moveDown, noEventSend)`
- Returns: attacher vehicle or nil; input joint table (`needsLowering`, `allowsLowering`, ...); joint index or nil; attacher joint desc (`allowsLowering`, `moveDown`, `jointType`) or nil; boolean; `true`
- Status: VERIFIED
- Evidence: Attachable.md:487, 334; AttacherJoints.md:2061, 1975, 3024, 6818; input joint fields set at Attachable.md:2131-2132
- Notes: `setJointMoveDown` moves only the hitch arms; Farmhand records that calling it on the tractor was a mistake for lowering a tool (farmhand/scripts/Commands.lua:1617-1620). Taca uses it only to lift a fold-middle tool's hitch when folding, as `Foldable.actionEventFold` does (Foldable.md:296).

### Lowering routes
- Signature: n/a (how the game lowers each kind of tool)
- Returns: n/a
- Status: VERIFIED (routes), PARTIAL (headers, see "LOWER_IMPLEMENT action fallback")
- Evidence: Attachable.md:4381 (setLoweredAll → handleLowerImplementByAttacherJointIndex); Foldable.md:3961 (onSetLoweredAll → setFoldMiddleState); Pickup.md:497 (onSetLoweredAll → setPickupState); AttacherJointControl.md:1060 (a tool with a height controller replaces LOWER_IMPLEMENT with its set-point action); additionalInputs/AISpec.lua:344-413 (technique only, all rights reserved)
- Notes: Attached tool with `spec_attacherJointControl.heightController` → "control" route. Attached tool with `spec_pickup`, or a fold-middle (`spec_foldable.foldMiddleAnimTime ~= nil`) → `setLoweredAll`. Other attached tool → `setLoweredAll` only when its input joint has `needsLowering ~= false` and `allowsLowering ~= false` and the attacher joint has `allowsLowering`. An input joint with `needsLowering == false` (40 base-game tools: front weights, balers, tank trailers per Farmhand) → `canLower = false`. Driven vehicle: own pickup → `setPickupState`; own fold-middle → `setFoldMiddleState`; else nothing to lower.

### Attachable:setLoweredAll
- Signature: `implement:setLoweredAll(doLowering, jointDescIndex)`
- Returns: nothing
- Status: VERIFIED
- Evidence: Attachable.md:4381 (body); AttacherJoints.md:3333 (handleLowerImplementByAttacherJointIndex checks `object:getAllowsLowering()` and the joint's `allowsLowering`, then `setJointMoveDown`); called by the game at AttacherJoints.md:5767 with `joint.jointIndex`; Farmhand in-game use (farmhand/scripts/Commands.lua:1621-1663)
- Notes: CORRECTION: defined on Attachable, not AttacherJoints as this ledger said before. `jointDescIndex` is required: with nil, `handleLowerImplementByAttacherJointIndex` returns at once and only the `onSetLoweredAll` listeners (fold-middle, pickup) react. Taca passes `attacher:getAttacherJointIndexFromObject(implement)`. Farmhand calls it without the index; its in-game success is probably on fold-middle and pickup tools; settled in game (Open items).

### Attachable:getAllowsLowering / getIsLowered
- Signature: `implement:getAllowsLowering()`, `vehicle:getIsLowered(defaultIsLowered)`
- Returns: `allowed, warning`; boolean
- Status: VERIFIED
- Evidence: Attachable.md:395, 1176; Foldable.md:628 (fold position limits), 1347 (fold-middle state); Pickup.md:232 (`spec_pickup.isLowered`); Vehicles/Vehicle.md:1921 (base returns false)
- Notes: `getIsLowered` reads the attacher joint's `moveDown`, which `setJointMoveDown` sets at once, so the read-back is immediate (Farmhand confirms in game, Commands.lua:1652-1658); the visible movement follows. A tool that is not pickup or fold-middle and answers `getAllowsLowering() == false` is refused (`blocked`).

### AttacherJointControl lowering
- Signature: `AttacherJointControl.actionEventAttacherJointControlSetPoint(implement, actionName, inputValue, callbackState, isAnalog)` (class function); `implement:getControlAttacherJointDirection()`
- Returns: nothing; `true` when the next press lowers (the tool is up)
- Status: VERIFIED
- Evidence: AttacherJointControl.md:94, 295, 1060; `heightController` set at AttacherJointControl.md:515
- Notes: A toggle: Taca calls it only when the read state differs from the wanted one. `lowered = not getControlAttacherJointDirection()`. Which base-game tools carry a height controller (combine headers are the likely ones) is not on disk.

### Pickup:setPickupState / getCanChangePickupState
- Signature: `vehicle:setPickupState(isPickupLowered, noEventSend)`, `vehicle:getCanChangePickupState(spec_pickup, newState)`
- Returns: nothing; boolean
- Status: VERIFIED
- Evidence: Pickup.md:724, 123; Trailer.md:387 overrides `getCanChangePickupState`; additionalInputs/AISpec.lua:372-387 (technique only)
- Notes: Used only for a driven vehicle with its own pickup (self-propelled baler, forage wagon). Attached pickups go through `setLoweredAll`.

### Foldable state
- Signature: fields `spec_foldable.hasFoldingParts`, `turnOnFoldDirection`, `foldMoveDirection`, `foldAnimTime`, `foldMiddleAnimTime`, `moveToMiddle`; `vehicle:getIsUnfolded()`
- Returns: `turnOnFoldDirection` is 1 or -1; `foldMoveDirection` is 0 at rest, ±1 while moving; `getIsUnfolded()` boolean
- Status: VERIFIED
- Evidence: Foldable.md:3405-3428 (onLoad: direction), 3503 (hasFoldingParts), 1736 (getIsUnfolded), 3986 (onUpdate sets `foldMoveDirection = 0` when the animation reaches its end)
- Notes: The working direction is `turnOnFoldDirection`: +1 by default, -1 when the vehicle file's `startAnimTime > 0.5` (the tool is stored with the animation at 1), and the XML `#turnOnFoldDirection` overrides both. "Ready for work" = `getIsUnfolded()`, which already uses that direction (and the middle time). `folding` = `math.abs(foldMoveDirection) > 0.1`, the game's own test in onUpdate. While moving, the state it will end in is `sign(foldMoveDirection) == turnOnFoldDirection` (technique from additionalInputs/AISpec.lua:440-447). Farmhand's fallback reads `foldMoveDirection < 0` as the inverted case (farmhand/scripts/Commands.lua:2677-2683): that mixes the movement direction with the working direction and is wrong for a tool at rest; not used.

### Foldable:setFoldState / getIsFoldAllowed / getIsFoldMiddleAllowed / setFoldMiddleState
- Signature: `vehicle:setFoldState(direction, moveToMiddle, noEventSend)`, `vehicle:getIsFoldAllowed(direction, onAiTurnOn)`, `vehicle:getIsFoldMiddleAllowed()`, `vehicle:setFoldMiddleState(doLowering)`
- Returns: nothing; `allowed, warning`; boolean; nothing
- Status: VERIFIED
- Evidence: Foldable.md:4748, 1149, 1187, 4715; the fold key's own use: Foldable.md:296 (actionEventFold); overrides of getIsFoldAllowed in AttacherJoints.md:2782, Combine.md:703, Pipe.md:376
- Notes: Unfold = `setFoldState(turnOnFoldDirection, true)`, fold = `setFoldState(-turnOnFoldDirection, false)`, both after `getIsFoldAllowed(direction, false)`; `moveToMiddle` is ignored when there is no middle time. Like the key, folding a fold-middle tool also lifts its hitch (`setJointMoveDown(index, false)`). Not instant: the animation runs over several seconds.

### TurnOnVehicle turn on rules
- Signature: `vehicle:getCanToggleTurnedOn()`, `vehicle:getCanBeTurnedOn()`, `vehicle:getIsTurnedOn()`, `vehicle:setIsTurnedOn(isTurnedOn, noEventSend)`, `vehicle:getIsPowered()`
- Returns: booleans; nothing; `powered, warning`
- Status: VERIFIED
- Evidence: TurnOnVehicle.md:565, 489, 735, 2136, 126 (actionEventTurnOn: toggle only when both `getCanToggleTurnedOn` and `getCanBeTurnedOn`); Attachable.md:671, 1281; Vehicles/Vehicle.md:2055; overrides: Foldable.md:756 (fold position), Sprayer.md:259 (empty tank), SowingMachine.md:370, Pipe.md:195, FillUnit.md:834
- Notes: `canPower = spec_turnOnVehicle ~= nil and getCanToggleTurnedOn()`: a combine header is turned on by the combine (`turnedOnByAttacherVehicle`) and so is not a power target itself. Refusal reasons: `getIsPowered() == false` → `engine_off`; sprayer empty (next entry) → `empty`; anything else → `blocked`. Turning off calls `setIsTurnedOn(false)` without the can-be-turned-on check. The flag is synchronous, so the read-back is reliable (Farmhand, Commands.lua:1603-1614).

### Sprayer empty check
- Signature: `spec_sprayer.needsToBeFilledToTurnOn`, `vehicle:getSprayerFillUnitIndex()`, `vehicle:getFillUnitFillLevel(fillUnitIndex)`
- Returns: boolean; fill unit index; litres
- Status: VERIFIED
- Evidence: Sprayer.md:259-283 (the rule), 802; state.md "FillUnit API" (FillUnit.md:1313)
- Notes: The game also accepts a supporting tank on another vehicle (`fillTypeSources`); Taca says `empty` only after `getCanBeTurnedOn()` already refused and the sprayer's own unit reads 0.

### Trailer tipping
- Signature: `vehicle:getTipState()`, `vehicle:startTipping(tipSideIndex, noEventSend)`, `vehicle:stopTipping(noEventSend)`; constants `Trailer.TIPSTATE_CLOSED`, `TIPSTATE_OPENING`, `TIPSTATE_OPEN`, `TIPSTATE_CLOSING`
- Returns: tip state constant; nothing; nothing
- Status: VERIFIED (functions, constant names); values not on disk
- Evidence: Trailer.md:730, 2153, 2208, 113 (actionEventManualToggleTip: CLOSED or CLOSING → `startTipping(nil, false)`, else `stopTipping()`); farmhand/scripts/Commands.lua:1679-1700 (in game: the `TOGGLE_TIPSTATE` callback fires but does not move the tipper; the direct call does)
- Notes: Compared only by name, never by number. `startTipping(nil)` uses the preferred tip side and silently does nothing when there is none, so the state is read back (`blocked` if unchanged). It empties the load where the trailer stands (ground), as the manual tip key does. Discharge into a trigger (`Dischargeable:setDischargeState`) is not used.

### Pipe state and Pipe.actionEventTogglePipe
- Signature: `Pipe.actionEventTogglePipe(vehicle, actionName, inputValue, callbackState, isAnalog)` (class function); fields `spec_pipe.numStates`, `targetState`, `currentState`
- Returns: nothing; steps `targetState` to the next allowed state (1 = stowed), or back to 1
- Status: VERIFIED
- Evidence: Pipe.md:141, 491 (getIsPipeStateChangeAllowed), 2014 (setPipeState sets `targetState` at once and `currentState = 0` while moving)
- Notes: `hasPipe = numStates >= 2`; `pipeOut = targetState > 1` (where it is going; Farmhand reads `currentState`, which is 0 while it moves). Called on the tool directly, so a combine's pipe answers even when the trailer is selected.

### Cover state and Cover.actionEventToggleCover
- Signature: `Cover.actionEventToggleCover(vehicle, actionName, inputValue, callbackState, isAnalog)` (class function); fields `spec_cover.hasCovers`, `state`, `covers`
- Returns: nothing; steps `state` 0 (all closed) → 1..#covers → 0, if `getIsNextCoverStateAllowed`
- Status: VERIFIED
- Evidence: Cover.md:62, 279, 1076; field set-up Cover.md:541-580
- Notes: `coverOpen = state > 0`. Trailer.md:557 and Pipe.md:457 add their own conditions to `getIsNextCoverStateAllowed`; the call shows its own warning and Taca reads the state back (`blocked` if unchanged).

### Attach target in range (attachableInfo)
- Signature: field `rootVehicle.spec_attacherJoints.attachableInfo` = `{ attacherVehicle, attacherVehicleJointDescIndex, attachable, attachableJointDescIndex, warning }`
- Returns: `attachable` is the implement the ATTACH key would attach now, or nil
- Status: VERIFIED
- Evidence: AttacherJoints.md:177-206 (actionEventAttach reads it), 5490-5512 (onUpdate refreshes it while the ATTACH action is registered, i.e. while the player drives), 7457 (updateVehiclesInAttachRange also searches attached implements' joints)
- Notes: Up to 5 frames stale by design. `attachTarget = { name = getFullName(attachable) }`.

### Attach the implement in range
- Signature: `attachable:isAttachAllowed(farmId, attacherVehicle)`, `vehicle:getActiveFarm()`, `vehicle:attachImplementFromInfo(info)`
- Returns: `allowed, warning`; farm id; `true` when attached
- Status: VERIFIED (isAttachAllowed, attachImplementFromInfo); getActiveFarm by overrides and its use in actionEventAttach
- Evidence: Attachable.md:1719; AttacherJoints.md:637, 177-193; Attachable.md:306 and Enterable.md:282 (getActiveFarm overrides)
- Notes: Taca reproduces the attach branch of `actionEventAttach` and never calls that function, because with nothing in range it detaches the selected tool instead. Server only (`isServer`); single player is the server.

### Detach the selected implement
- Signature: `implement:isDetachAllowed()`, `implement:startDetachProcess(noEventSend)`
- Returns: `allowed, warning, showWarning`; `true` when detached now, `false` when a support animation runs first (it then detaches itself)
- Status: VERIFIED
- Evidence: Attachable.md:1752, 4488; AttacherJoints.md:230 (actionEventDetach), and its isDetachAllowed override; Cylindered.md:867 and Foldable.md:2303 overrides
- Notes: Taca returns `true` once the process has started. The driven vehicle cannot be detached (`not_supported`).

### Kind from specializations
- Signature: spec tables `spec_sowingMachine`, `spec_plow`, `spec_cultivator`, `spec_sprayer`, `spec_mower`, `spec_cutter`, `spec_baler`, `spec_shovel`, `spec_trailer`; attacher joint `jointType == AttacherJoints.JOINTTYPE_ATTACHABLEFRONTLOADER`
- Returns: n/a
- Status: VERIFIED (names)
- Evidence: each name is the `self.spec_*` table used throughout its own luadoc file (SowingMachine.md, Plow.md, Cultivator.md, Sprayer.md, Mower.md, Cutter.md, Baler.md, Shovel.md, Trailer.md); FrontloaderAttacher.md:103-113 (front loader joint type)
- Notes: First match wins in that order (a seed drill with a cultivator is a seeder). A `spec_sprayer` tool is split further: see "Sprayer kinds". A front loader frame reads `loader` through its joint type; a bucket through `spec_shovel`. Anything else is `other`.

### Sprayer kinds
- Signature: `spec_sprayer.isManureSpreader`, `spec_sprayer.isSlurryTanker`; `vehicle:getSprayerFillUnitIndex()`; `vehicle:getFillUnitSupportsFillType(fillUnitIndex, fillType)`; `FillType.LIME`, `FillType.HERBICIDE`
- Returns: `getFillUnitSupportsFillType` returns the unit's `supportedFillTypes[fillType]` (true or nil), or false for an unknown unit
- Status: VERIFIED (source), kinds UNVERIFIED in game
- Evidence: Specializations/Sprayer.md:1429-1432 (both flags, set on load from the tank's fill types); Specializations/FillUnit.md:1697-1703 (getFillUnitSupportsFillType); Specializations/Sprayer.md:533 and ExtendedSprayer.md:754 (`FillType.LIME`); `FillType.HERBICIDE` as in state.md "Fill unit roles"
- Notes: Order: a manure spreader or slurry tanker is `fertiliser`; a tank that takes lime is `spreader`; one that takes herbicide is `sprayer`; anything else, or a game that cannot answer, is `fertiliser`. `getFillUnitSupportsFillType` is used, not `getFillUnitAllowsFillType` (FillUnit.md:1084), because the latter also depends on what is in the tank now.

### Working speed limit
- Signature: `vehicle:getRawSpeedLimit()`
- Returns: km/h; `math.huge` when the vehicle file sets none
- Status: VERIFIED
- Evidence: Vehicles/Vehicle.md:2439, 4255 (`vehicle.base.speedLimit#value`)
- Notes: `workKph` is nil when the value is not a finite positive number. `getSpeedLimit(onlyIfWorking)` (Vehicles/Vehicle.md:3098) folds in damage and the whole train; not used for the per-tool value.

### LOWER_IMPLEMENT action fallback
- Signature: `engine:raiseAction("LOWER_IMPLEMENT")` (section C, Dispatch via g_inputBinding.events)
- Returns: ok, reason
- Status: PARTIAL
- Evidence: AttacherJoints.md:5132 (the action is registered on the selected implement, or on the single implement when the root is selected); farmhand/scripts/Commands.lua:1626-1667 (in game: a combine header ignores `setLoweredAll` and the action moves it)
- Notes: Used only for a `setLoweredAll` tool that is the selected one, whose read-back did not change, and that the game did not refuse (`getAllowsLowering`). It is a toggle and its success cannot be read back for such a tool, so Taca reports the raise as success. Which base-game headers take this path rather than the "control" route is settled in game.

### Lights
- Signature: `setLightsTypesMask(mask, force, playSound)`, `setBeaconLightsVisibility`, `setTurnLightState`
- Returns: nothing
- Status: PARTIAL
- Evidence: communityLuadoc/docs/script/Specializations/Lights.md:675, 1963, 2609, 2752, 2877, 3009; vdTelemetry/vdTelemetry/src/command/LightControl.lua
- Notes: Argument lists were not rechecked per function. Taca does not call these: the driving code reads and switches lights through section H ("Lights state read-back", "Raise the game's light actions").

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
- Evidence: communityLuadoc/docs/script/Specializations/AIModeSelection.md:58, 92 (WORKER mode: after the hire permission check, `toggleAIVehicle()`), 98 (STEERING_ASSIST mode: the same key toggles the assist), 380 (registered on TOGGLE_AI), 735; AIJobVehicle.md:666 (`toggleAIVehicle`: with no startable job it opens the in-game menu); AIAutomaticSteering.md:191, 250
- Notes: Tap = press then release; hold opens a dialog. What the key does depends on the vehicle's AI mode, so Taca presses it to start or stop a worker only when the mode is `AIModeSelection.MODE.WORKER`, and to start only when `getCanStartAIVehicle()` and `getHasStartableAIJob()` are true, so it never opens the menu. The hire permission check and the wages stay the game's own. For the steering assist Taca calls `setAIAutomaticSteeringEnabled` directly (below), not this key.

### AIJobVehicle:getHasStartableAIJob
- Signature: `vehicle:getHasStartableAIJob()`
- Returns: boolean (assumed)
- Status: PARTIAL (registered; body not read)
- Evidence: communityLuadoc/docs/script/Specializations/AIJobVehicle.md:623 (registerFunction), :666 (toggleAIVehicle opens the menu when there is no startable job); AIJobVehicle.md:29 (getCanStartAIVehicle)
- Notes: Called through `engine:call`; a missing function gives `not_supported`. In-game check: on a field with no job prepared, Taca's worker start answers `not_ready` and no menu opens.

### AIAutomaticSteering:setAIAutomaticSteeringEnabled
- Signature: `setAIAutomaticSteeringEnabled(isEnabled, segmentIndex, segmentIsLeft, noEventSend)`; state `spec_aiAutomaticSteering.steeringEnabled`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/AIAutomaticSteering.md:1344 (`isEnabled = nil` toggles)
- Notes: Taca always passes a boolean, so it never toggles by accident.

### AIAutomaticSteering:getIsAIAutomaticSteeringAllowed
- Signature: `vehicle:getIsAIAutomaticSteeringAllowed()`
- Returns: boolean
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/AIAutomaticSteering.md:239 (needs a guidance course and a segment)
- Notes: Checked before switching on; false gives `assist_unavailable`.

### Steering assist guide lines setting
- Signature: `g_gameSettings:getValue(GameSettings.SETTING.STEERING_ASSIST_LINES)`; action `TOGGLE_AI_STEERING_LINES`
- Returns: boolean
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/AIAutomaticSteering.md:74, 91-92 (the action callback flips the setting), 663
- Notes: Taca raises the game's action (the setting write stays the game's) and reads the setting back.

### Time scale / pause
- Signature: `g_currentMission:setTimeScale(n)`, `missionInfo.timeScale`
- Returns: nothing
- Status: PARTIAL
- Evidence: farmhand/scripts/Commands.lua:849-930, 1331-1394
- Notes: Host-only. The Farmhand pause path is dead (contradicts the RESEARCH.md claim).

## D. Input registration

### g_inputBinding:registerActionEvent
- Signature: `g_inputBinding:registerActionEvent(actionName, target, callback, triggerUp, triggerDown, triggerAlways, startActive, callbackState, disableConflictingBindings)`; the game calls `callback(target, actionName, inputValue, callbackState, isAnalog, isMouse, ...)`
- Returns: success, eventId
- Status: VERIFIED (first eight parameters, corrected 2026-11-29: was PARTIAL from a type stub); PARTIAL (the ninth)
- Evidence: base call sites, all in the same order: communityLuadoc/docs/script/GUI/Gui.md:1561-1589 (key-down `false, true, false, true`; key-up `true, false, false, true`); Player/PlayerInputComponent.md:755-807 (axes `false, false, true, true, nil, true`; `ENTER` key-down); Vehicles/VehicleCamera.md:789-790 (look axes `false, false, true, true, nil`); GUI/IngameMapElement.md:988-989 (8th argument -1/1 is the callback state); mods: courseplay/Courseplay.lua:144, taskList/main.lua:1039-1041 (key-down `false, true, false, true`); vdTelemetry/fsTypes/Vehicle.lua:50 (type stub naming all nine); callback shape: Vehicles/VehicleCamera.md:59 and Player/PlayerInputComponent.md:487 (`actionName, inputValue, callbackState, isAnalog, isMouse` after the target)
- Notes: Key-down only = `false, true, false, true`; every frame (axes) = `false, false, true, true`. The ninth parameter's meaning is only the stub's name; Taca does not pass it. Register between the game's `beginActionEventsModification` and `endActionEventsModification`, which the global player rebuild already provides (Global on-foot actions).

### g_inputBinding:removeActionEvent / setActionEventTextVisibility
- Signature: `g_inputBinding:removeActionEvent(eventId)`; `g_inputBinding:removeActionEventsByTarget(target)`; `g_inputBinding:setActionEventTextVisibility(eventId, visible)`
- Returns: nothing
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Vehicles/VehicleCamera.md (removeActionEvent of its look events), GUI/TabbedMenu.md, Player/PlayerInputComponent.md:1007, :1012 (`removeActionEventsByTarget(self)`), InputBinding.md:8-9 (class description names both); courseplay/Courseplay.lua:147 and taskList/main.lua:1042 (`setActionEventTextVisibility(id, false)` on a global action); Specializations/Enterable.md:2075
- Notes: What `removeActionEvent` does with an id the game already dropped (context rebuilt) is not shown: Taca calls it through `engine:call`. Hiding the text keeps Taca's actions out of the F1 help box.

### InputAction.<name> for a modDesc action
- Signature: `InputAction[actionName]` holds every action declared in a loaded modDesc as well as the game's own
- Returns: the action identifier passed to `registerActionEvent`
- Status: VERIFIED
- Evidence: courseplay/Courseplay.lua:144 (`InputAction.CP_OPEN_INGAME_MENU`, declared at courseplay/modDesc.xml:463); taskList/main.lua:1040 (`InputAction.TL_SHOW_TASKS`); mouseSteering/src/misc/MouseSteeringInputController.lua:61
- Notes: The value's type is not shown; Taca only passes it through.

### Vehicle:addActionEvent / addPoweredActionEvent
- Signature: see vdTelemetry/fsTypes/Vehicle.lua:50
- Returns: success, eventId
- Status: VERIFIED
- Evidence: fs25skill/skill/fs25-modding-skill/references/lua-source-index/Vehicle.lua:2615-2670; communityLuadoc/docs/script/Vehicles/Vehicle.md:5954 (removeActionEvents)
- Notes: Use inside `onRegisterActionEvents(isActiveForInput, isActiveForInputIgnoreSelection)`.

### Global on-foot actions
- Signature: append to or overwrite `PlayerInputComponent.registerGlobalPlayerActionEvents(self, contextName)`; register the mod's actions inside with `g_inputBinding:registerActionEvent(InputAction.X, self, callback, false, true, false, true)`
- Returns: n/a
- Status: VERIFIED (that it is called in both contexts and that mods register there); PARTIAL (its body is not on disk)
- Evidence: communityLuadoc/docs/script/Player/PlayerInputComponent.md:748-750 (on foot: called with no argument inside `beginActionEventsModification(PlayerInputComponent.INPUT_CONTEXT_NAME)`); Specializations/Enterable.md:2066-2072 (in a vehicle: `Enterable:onRegisterActionEvents` calls `g_localPlayer.inputComponent:registerGlobalPlayerActionEvents(Vehicle.INPUT_CONTEXT_NAME)` each time the vehicle context is built); courseplay/Courseplay.lua:101-111, :137-152 (hook installed from `loadMap`, overwritten form passing `...` through); taskList/main.lua:1038-1049 (hook installed at source time); both actions are declared without a category (shell-ui.md: modDesc.xml global actions)
- Notes: This is how the references keep one action alive across the context switch: the game itself re-runs the function whenever it rebuilds the on-foot or the vehicle context, so the hook re-registers. Contexts: `Vehicle.INPUT_CONTEXT_NAME`, `PlayerInputComponent.INPUT_CONTEXT_NAME`. Taca appends through `engine.hooks` at start-up (as Courseplay, from `loadMap`) and replaces its own previous events for that context first, because whether the game drops them on a rebuild is not shown. A start-up from the first `update` (loadMap skipped) may come after the first on-foot build; the actions then appear at the next context switch. In-game check: load a save, press each TACA_* key on foot, enter a vehicle, press again, leave, press again; each press gives one log line.

### Relative mouse movement
- Signature: register own events on `InputAction.AXIS_LOOK_LEFTRIGHT_VEHICLE` / `AXIS_LOOK_UPDOWN_VEHICLE` (vehicle context) and `AXIS_LOOK_LEFTRIGHT_PLAYER` / `AXIS_LOOK_UPDOWN_PLAYER` (on foot) with `false, false, true, true`; the callback gets `(target, actionName, inputValue, callbackState, isAnalog, isMouse)`; the game turns a mouse value into camera radians with `inputValue * 0.001 * 16.666`
- Returns: per-frame movement
- Status: VERIFIED (axis names, callback shape, mouse factor); PARTIAL (a second event on the same action in a context; units relative to the screen; sign of up/down)
- Evidence: communityLuadoc/docs/script/Vehicles/VehicleCamera.md:59-65 (`if isMouse then inputValue = inputValue * 0.001 * 16.666`), :789-790; Player/PlayerInputComponent.md:487-511 (same factor), :763-767; mouseSteering/src/misc/VehicleCameraExtension.lua:85-91, :127-133 (reads the same mouse value per frame by overwriting `VehicleCamera.actionEventLookLeftRight`; GPL, technique only); Input/InputBinding.md:47-54 (a context keeps a list of events per action, so more than one is supported by the data structure); shell-ui.md: Cursor position while the cursor is hidden
- Notes: `ports.input.mouseDelta` sums the mouse values (gamepad values are ignored through `isMouse`) times the game's factor and hands one frame's total to every caller of that frame. That this is "screen units" is a working assumption: 1 unit = the camera turn the game would make, in radians. In-game checks (spike S11): (1) the camera still turns with Taca loaded (our extra event does not replace the game's); (2) with the cursor shown, sweep the mouse across the screen and compare the summed delta with the change in `mouseEvent` posX, then set `InputAdapter.MOUSE_AXIS_SCALE`; (3) mouse up gives which sign of dy.

### Game default bindings
- Signature: the game's default `inputBinding` list
- Returns: n/a
- Status: UNVERIFIED
- Evidence: none on disk (searched the LUADOC, the skill package and every reference for an inputBinding/default keymap; only mod modDescs exist); {SK}/basics/input-bindings.md:409-412 says only "avoid WASD, E, Q"
- Notes: No single key can be shown free, so TACA_TOOL, TACA_STOP, TACA_FASTER and TACA_SLOWER ship without a default key (the player binds them once in the controls menu; the Action Wheel and the "All actions" screen reach the same commands by mouse). TACA_BOARD = `MOUSE_BUTTON_X1`, the first side button. TACA_LOOK = `MOUSE_BUTTON_RIGHT` and TACA_WHEEL = `MOUSE_BUTTON_MIDDLE` follow shipped mods' defaults (courseplay/modDesc.xml:437, autoDrive/modDesc.xml:125), not proof of no clash. In-game check (spike S11): open the controls menu, look for a conflict marker on each TACA_* row, and print the bindings of a few base actions.

### modDesc binding syntax, mouse buttons
- Signature: `<actions>/<inputBinding>` with `MOUSE_BUTTON_*`
- Returns: n/a
- Status: VERIFIED (`MOUSE_BUTTON_RIGHT`, `MIDDLE`, `X1`); UNVERIFIED (`X2` and higher)
- Evidence: mouseSteering/modDesc.xml:231-262; courseplay/modDesc.xml:436-438 (`MOUSE_BUTTON_RIGHT`); autoDrive/modDesc.xml:124-126 (`MOUSE_BUTTON_MIDDLE`); vehicleExplorer/modDesc.xml:80 (`MOUSE_BUTTON_X1`); additionalInputs modDesc
- Notes: X2 not found anywhere. Lua constants `Input.MOUSE_BUTTON_WHEEL_UP/DOWN` seen (mouseSteering/src/misc/MouseSteeringInputController.lua:88-90).

## E. Camera

### VehicleCamera look handlers
- Signature: `VehicleCamera.actionEventLookLeftRight(self, actionName, inputValue, callbackState, isAnalog, isMouse)`, `actionEventLookUpDown`, `zoomSmoothly(offset)`
- Returns: nothing
- Status: VERIFIED
- Evidence: fs25skill/skill/fs25-modding-skill/references/lua-source-index/VehicleCamera.lua:388, 739-741, 874-939; mouseSteering/src/misc/VehicleCameraExtension.lua:85-124
- Notes: Callback is captured at camera activation (VehicleCamera.lua:739-740), so overwrite class functions at mission-finished before first activation. Taca's overwrite drops the call only when `isMouse` is set and look is gated, so keys and gamepad still look. A camera already active when Taca starts keeps the stock callback until it is next activated (Open items).

### VehicleCamera:zoomSmoothly
- Signature: `camera:zoomSmoothly(offset)`
- Returns: nothing
- Status: VERIFIED
- Evidence: fs25skill/skill/fs25-modding-skill/references/lua-source-index/VehicleCamera.lua:388; autoDrive/scripts/AutoDrive.lua:244 (MIT: overwrites `VehicleCamera.zoomSmoothly` to block wheel zoom); vehicleExplorer and mouseSteering do the same (technique only)
- Notes: A method call on the camera, so a class overwrite applies at once. Blocking it also blocks keyboard zoom while the gate is on (Open items).

### Camera reset / look behind
- Signature: set `camera.rotY = camera.origRotY - math.pi` on the active camera; restore the saved `rotY`
- Returns: nothing
- Status: VERIFIED (fields and per-frame use); PARTIAL (technique from a GPL mod, not seen in game with Taca)
- Evidence: fs25skill/skill/fs25-modding-skill/references/lua-source-index/VehicleCamera.lua:504, 972 (`update` applies `rotY` every frame through `updateRotateNodeRotation`), :939 (`resetCamera`); mouseSteering/src/misc/MouseSteeringCameraRotation.lua:461-483 (GPL, technique only)
- Notes: No base-game look-behind InputAction found. Taca acts only on a rotatable camera with numeric `rotY` and `origRotY`, else `not_supported`, and restores only on the same camera. In-game check: in a cab, look behind and back; the view turns 180 degrees and returns.

### Enterable camera switching
- Signature: `Enterable:setActiveCameraIndex(index)`, `getActiveCamera()`, `actionEventCameraSwitch(...)`; `spec_enterable.camIndex`, `numCameras`
- Returns: camera table
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Enterable.md:2640, 249, 92
- Notes: Taca calls `setActiveCameraIndex(camIndex + 1)` directly (the game wraps past the last camera), because CAMERA_SWITCH is also an on-foot action name and raising it by name could reach the wrong event. Fewer than two cameras gives `not_supported`.

## F. Player on foot

### PlayerInputComponent move handlers
- Signature: `onInputMoveForward(_, inputValue)`, `onInputMoveSide(_, inputValue)`, `onInputRun(_, inputValue)`, `resetState()`; `update(dt)` exists (called by the state machine)
- Returns: nothing
- Status: VERIFIED (handlers); PARTIAL (`update(dt)`: no body on disk, corrected 2026-11-29: the earlier citation :740 is inside registerActionEvents)
- Evidence: communityLuadoc/docs/script/Player/PlayerInputComponent.md:568 (onInputMoveForward: dead zone, locked check, `moveForward = moveForward - inputValue`), 634, 662 (onInputRun sets the run axis), 842 (resetState); StateMachine/PlayerOnFootStateMachine.md:198-247 (`updateAsCurrent` calls `inputComponent:update(dt)`, then reads the world direction and walk axis)
- Notes: Taca prepends to `PlayerInputComponent.update` (through `engine.hooks`) and calls the handlers there, once per frame, for the local player only. Sign: the world direction is built from `-localX, localZ`, which suggests positive `moveForward` is forward, so Taca passes `-forward`; PROVISIONAL (spike S3). Whether `update` turns the inputs into movement before `resetState` is not shown.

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
- Evidence: mouseSteering/src/misc/MouseSteeringInputController.lua:103; communityLuadoc/docs/script/Specializations/Enterable.md:1029-1050 (`Enterable:interact(player)` calls `player:requestToEnterVehicle(self)`)
- Notes: Usage only; the Player luadoc has no definition. Taca calls `requestToEnterVehicle` for "Go there" and Next vehicle (`fleet.enter`, FleetAdapter), after its own owned and `getIsEnterable` checks; entering the nearest vehicle on foot goes through the on-foot ENTER handler (next entries), which keeps the game's checks. In-game check: `fleet.enter` reads the controlled vehicle back in the same frame, so if the game enters a frame later the command answers `failed` although the player ends up in the vehicle; run `tacaRun fleet.enter id=<id>` and compare the answer with what happened. If it is late, `fleet.enter` needs a wait step like the fold and lower commands.

### PlayerInputComponent:onInputEnter
- Signature: `inputComponent:onInputEnter()`
- Returns: nothing
- Status: VERIFIED (body); PARTIAL (called from a mod)
- Evidence: communityLuadoc/docs/script/Player/PlayerInputComponent.md:394, 410 (returns when `g_time <= mission.lastInteractionTime + 200`), 414-416 (`mission.interactiveVehicleInRange:interact(self.player)`)
- Notes: Called directly on `g_localPlayer.inputComponent` because ENTER is also a vehicle action name. Taca checks the 200 ms cool-down first and answers `too_soon`. In-game check: walk to a tractor, use Taca's enter, see the player in the cab.

### Vehicle in range for entering
- Signature: `g_currentMission.interactiveVehicleInRange`, `g_currentMission.lastInteractionTime`
- Returns: vehicle or nil; ms
- Status: VERIFIED (read by the game's handler)
- Evidence: communityLuadoc/docs/script/Player/PlayerInputComponent.md:410-416
- Notes: Read for the on-foot snapshot `enterTarget`; nil gives `nothing_in_range`.

## Open items
- AIAutomaticSteering cancel rule: confirm in game that WHEEL-category constant steering keeps GPS assist on.
- Cruise constants, MotorState, tip/discharge enums: print the values in game (Taca reads the cruise and motor constants by name, so only the record is open).
- Driving, automatic reverse: confirm `setTargetSpeedAndDirection(fraction, -1)` reverses at the asked speed and that the player's pedal takes over.
- Driving, manual direction change: confirm the gear direction (`getDrivingDirection`) reads back on the same frame after raising DIRECTION_CHANGE / _POS / _NEG in single player; if not, the direction command's immediate confirm fails.
- Driving, hold stopped: on a slope, confirm the vehicle stays put after `brakeToStop` clears its flag at 1 km/h; Taca does not re-assert it.
- Driving, raise by name: TOGGLE_AI, TOGGLE_LIGHTS, TOGGLE_BEACON_LIGHTS and DIRECTION_CHANGE* are found by action name in `g_inputBinding.events`; confirm the event found is the vehicle's when more than one context registers the name.
- Worker start: confirm `getIsAIActive()` is true on the frame after the TOGGLE_AI tap (the command reads it back at once), and that with no prepared job nothing opens.
- Camera gates: a camera already active when Taca starts keeps the stock look callback until next activated; blocking `zoomSmoothly` also blocks keyboard zoom while the gate is on. Reverser seats (ReverseDriving) are not handled by look behind.
- Lights signatures: re-read exact argument lists before coding.
- registerActionEvent: order settled from base call sites; the ninth parameter (`disableConflictingBindings` per a type stub) is not used.
- Global TACA_* actions in both contexts, once per press, after each context switch (see "Global on-foot actions").
- Look-axis mouse delta: camera still turns; scale and sign of dy (see "Relative mouse movement").
- Game default bindings: conflicts for right and middle mouse; which single keys are free (see "Game default bindings").
- MOUSE_BUTTON_X2 binding name and Lua constants for X1/X2.
- Camera look behind: test `rotY = origRotY - math.pi` and the restore in game.
- On-foot walking (spike S3): confirm that calling `onInputMoveForward(nil, -forward)` from a prepend on `PlayerInputComponent.update` walks the player forward (sign) and that `onInputRun(nil, 1)` runs; `update`'s body is not on disk. Enter via `onInputEnter`: confirm it enters the vehicle in range.
- Time scale and pause: test `setTimeScale` in multiplayer and single player.
- `updateVehiclePhysics` argument count: confirm.
- Tools: `setLoweredAll(doLowering, jointDescIndex)` on a plain implement (plough, cultivator): confirm in game that the implement lowers and `getIsLowered()` flips at once (Farmhand passes no index).
- Tools: combine headers: print `spec_attacherJointControl.heightController ~= nil` for a base-game header; if nil, confirm the LOWER_IMPLEMENT fallback lowers it and whether `getIsLowered()` follows.
- Tools: print `Trailer.TIPSTATE_*` values and confirm `startTipping(nil, false)` empties a tipper on the ground.
- Tools: SWITCH_IMPLEMENT selection order on a tractor with two implements (does the cycle stop on the tractor itself?).
- Tools: print `kind` for a field sprayer (expect `sprayer`), a solid fertiliser and lime spreader (expect `spreader`), and a manure spreader and a slurry tanker (expect `fertiliser`).
- Tool axes: confirm a front loader arm moves when `Cylindered.actionEventInput` is called from the mod update each frame (the game's own triggerAlways input event may write 0 first or after; Farmhand drives `tool.move` from its update and reports it works). Confirm the y-to-arm, x-to-bucket pairing and the sign.

## G. Tool axes

### Cylindered moving tools
- Signature: `spec_cylindered.movingTools[i]` with `axis` (action name), `axisActionIndex`, `controlGroupIndex`, `invertAxis`, `easyArmControlActive`, `isEasyControlTarget`, `move`; `spec_cylindered.currentControlGroupIndex`; `vehicle:getIsMovingToolActive(movingTool)`
- Returns: tables; boolean (`isActive and hasRequiredConfigurations`)
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Cylindered.md:2237-2240 (axis fields loaded), 473 (getIsMovingToolActive), 3529 (onRegisterActionEvents: an axis event per tool with `axisActionIndex`, in the current control group, matching the easy-arm setting; `callbackState = i`); farmhand/scripts/Commands.lua:388-408 (in game: a loader's tools carry AXIS_FRONTLOADER_ARM / _TOOL, a wheel loader AXIS_CRANE_*)
- Notes: Taca offers exactly the tools the game would register an axis for: `axisActionIndex ~= nil`, `controlGroupIndex == 0 or == currentControlGroupIndex`, easy-arm rule, `getIsMovingToolActive`. The driven vehicle first, then attached implements depth first. Pair n = tools 2n-1 and 2n.

### Cylindered.actionEventInput
- Signature: `Cylindered.actionEventInput(vehicle, actionName, inputValue, callbackState, isAnalog, isMouse)` (class function; `callbackState` is the moving tool index)
- Returns: nothing; sets `movingTools[callbackState].move` (negated when `invertAxis`, scaled by the arm sensitivity setting) and raises the input dirty flag
- Status: VERIFIED (body); PARTIAL (being called from a mod each frame)
- Evidence: communityLuadoc/docs/script/Specializations/Cylindered.md:141 (body), 3715 (onUpdate integrates `move` every frame on the server; `move` is kept until the next input, not reset per frame); farmhand/scripts/Commands.lua:520-545, 605-640 (in game: feeding the event callback with `callbackState` and `isAnalog = true`, or writing `move`, drives the joint)
- Notes: Taca passes `isAnalog = true, isMouse = false` (the mouse branch rescales by frame time and locks the weaker axis). Every controllable tool gets a value every call, 0 for those outside the chosen pair, so `(0, 0)` or a pair change stops all movement. Uncertain: the game's own axis event is registered with triggerAlways and may write 0 in the same frame (Open items).

### Easy arm control setting
- Signature: `g_gameSettings:getValue(GameSettings.SETTING.EASY_ARM_CONTROL)`
- Returns: boolean
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Cylindered.md:3529 (read in onRegisterActionEvents)
- Notes: Unreadable reads as off.

## H. Lights (driving)

### Lights state read-back
- Signature: `vehicle:getLightsTypesMask()`; `spec_lights.maxLightStateMask`, `lightStates`, `beaconLights`; `vehicle:getBeaconLightsVisibility()`
- Returns: number (bit mask); number; tables; boolean
- Status: VERIFIED
- Evidence: communityLuadoc/docs/script/Specializations/Lights.md:933 (getLightsTypesMask), 1750 (`maxLightStateMask = 2 ^ (maxLightState + 1) - 1`), 1662-1681 (`lightStates` built from the vehicle XML), 1476-1480 (`beaconLights`), 657 (getBeaconLightsVisibility)
- Notes: Lights on = `getLightsTypesMask() % (maxLightStateMask + 1) > 0`, i.e. any light type up to the highest one the vehicle has; plain arithmetic, so no `bit32` is needed. Beacons are offered only when `beaconLights` is non-empty. Complements the PARTIAL "Lights" entry in section B, which Taca's driving code does not use.

### Raise the game's light actions
- Signature: actions `TOGGLE_LIGHTS` (callback `Lights.actionEventToggleLights`: `setNextLightsState(1)`) and `TOGGLE_BEACON_LIGHTS` (callback `Lights.actionEventToggleBeaconLights`: `setBeaconLightsVisibility(not beaconLightsActive)`), both only when `getCanToggleLight()`
- Returns: nothing
- Status: VERIFIED (callbacks); PARTIAL (raised by name from a mod, see "Dispatch via g_inputBinding.events")
- Evidence: communityLuadoc/docs/script/Specializations/Lights.md:184, 93, 681, 2861-2898 (setNextLightsState cycles through `lightStates` and wraps to 0 = off)
- Notes: Taca presses TOGGLE_LIGHTS until the read-back matches the asked state, at most `#lightStates + 1` times, else `blocked`; one press for the beacon, then read back. Pressing the game's action keeps its sound, event sending and `getCanToggleLight` rule. In-game check: lights on, off, beacon on, off from Taca, each with the lamps seen and the snapshot matching.
