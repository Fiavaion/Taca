# S6 — Worker start and stop messages

**Question.** Do AI job messages arrive with usable typed reasons?

**Pass condition.** Start and stop events are logged with a reason class for: finished,
stopped by user, out of seed, tank full, blocked.

**Status: PROVISIONAL — not run in the game.**

## Answer so far

- The game publishes `AI_JOB_STARTED` and `AI_JOB_STOPPED`; the stop carries the job and a
  message object. `job.startedFarmId` tells whose job it is.
- The message's class is found through the game's own message registry
  (`aiMessageManager:getMessageIndex`), which gives one of 27 registered names. Taca maps
  each name to a reason class in one table (`AiAdapter.REASONS`); a name it does not know
  becomes `unknown` and shows as a plain "stopped".
- Where the game raises "out of fuel", "broken", "blocked" and "grain tank full" is not in
  the sources on disk. An empty seeder raises the out-of-fill message.
- If the stop message type is missing in the installed game, Taca falls back to comparing the
  job list once a second and reports a vanished job as `unknown`. It logs one line saying
  which route is in use.

Evidence: `docs/engine/state.md` section A.

## In-game check

With the log level at "info" (Settings → Diagnostics), start a worker and make it stop in
each way, reading the `[Taca]` line and the notice each time:

| Make it stop by | Expected |
|---|---|
| finishing a small field | a quiet "finished" notice, no card |
| stopping it from the Farm Board | no card |
| an empty seeder | an urgent notice with a sound, and a "Needs attention" card naming the vehicle and "out of seed" within 2 s |
| a full grain tank (combine) | card saying the tank is full |
| parking something in its way | card saying it is blocked |

Record the registry name logged for each, and any that shows as a plain "stopped".

## If it fails

PRD fallback, already built: poll the job list and diff.

## Result

Not run yet.
