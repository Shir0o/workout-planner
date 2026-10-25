# Personal MVP gaps run

Date: 2026-10-24
Branch: `feat/personal-mvp-gaps`
Base: `dd8f308`

## Goal

Make the app hold up for one person using it in a gym. The predicate is a walkthrough on the real app:

1. Start a workout, log a set, kill the app, reopen it, and resume without losing the set or the elapsed time.
2. Add an exercise with a target weight, edit it later, and see that target on the next session.
3. Start a new plan and get the old plan back from Other plans.
4. Delete a session and import a JSON backup.
5. Log in lb and see the same weight in the logger, the day log, and the e1RM list.

## Status

All six units are implemented.

- Session resume and wall-clock timers: `3f14bdb`.
- Exercise targets and plan archive: `cd72ed9`, merged into this branch.
- Backup import, lb day log, and session delete: `735c886`, `8a021c4`, and the integration commits.
- kg as the stored unit, empty-finish guard, plan week, and the export summary fix: the integration commit on this branch.

Verification at the integration commit:

- `flutter analyze` reports no issues.
- `flutter test` passes 231 tests with 1 skipped, the existing backend smoke test.
- `npx playwright test` passes 6 tests, including a logged set that survives a browser reload.
- Browser screenshots cover Today with a resumed session, the edit-exercise sheet, the new-plan confirm, and the import sheet.
- An independent review of the diff found four state-loss paths. The branch now persists short-on-time sets, blocks plan edits during a session, merges imported plans instead of discarding them, and treats legacy lb logs as kg.

## Units

Each unit ends with `flutter analyze` and `flutter test` green before the next starts.

1. **Resume and timers.** Persist an active session. Reopen into it. Compute session and rest elapsed time from timestamps. Stop rest at target with a haptic.
2. **Exercise targets.** One add-or-edit sheet with name, role, sets, reps, target weight, and rest. Write target values in kg.
3. **Plan safety.** Archive the active plan before a new one. Load and activate Other plans. Delete a workout, except the last one.
4. **History safety.** Delete a session. Do not log an empty finish. Paste a JSON backup to import.
5. **kg as the stored unit.** Convert only at display and input edges. Fix volume, e1RM, last-session hints, and day-log editing for lb.
6. **Week and dead ends.** Derive the plan week from a stored plan start date. Wire the empty-state manual button.

## Out of scope

- Downloading history from D1. Issue #48 also needs a stable account identity (#34), so it does not restore a reinstall on its own.
- Deploying the Worker and setting `API_BASE_URL`. Issue #40 needs the owner's Cloudflare account.
- Push notifications and Live Activities. Issue #35.
- Store billing and coach features. Issues #36 and #37.

## Data shapes

- `ActiveSession { workoutId, startedAt, shortOnTime, shortWorkout? }` stores the session identity and start time. Set progress stays in the plan, except for short-on-time sessions, which store their one-off workout.
- `ExerciseDraft { name, role, sets, reps, weightKg, restSeconds }` is the input for both add and edit.
- Every stored weight is kg. `WorkoutSet.unit`, `CompletedSetLog.unit`, and display widgets convert at the edge. `LoggedSet.weight` is kg.
- `ImportBundle { plans, sessionLogs }` is the parsed backup. Import merges sessions by id and replaces the active plan.

## Verification

- `flutter analyze`
- `flutter test`
- `flutter test test/workout_session_test.dart` for resume and timers
- `flutter test test/plan_change_test.dart test/local_storage_service_test.dart`
- `npm test` in `backend/` only if this run touches the Worker. It does not.
- Browser screenshots of Today with a resumed session, the exercise editor, the new-plan confirm, and the import dialog.

## Decision log

- Session progress stays on the plan, not in `ActiveSession`. It is already persisted there and moving it would touch every logger path for no user-visible gain.
- Short-on-time sessions store their adapted workout in `ActiveSession` because that workout does not exist in the plan.
- Import reads pasted JSON, not a file picker. The app already exports to the clipboard, and a file picker adds two platform dependencies for one personal-use flow.
- Plan week uses a local `planStartedAt` timestamp, not a new `Plan` field. A plan field would change the Worker schema and the MCP contract.
- The Worker stays unchanged. Server history restore is deferred with #48.
- An empty finish ends the active session without writing a log, and shows "No sets logged".
- Session delete is local only. The Worker has no session delete route, so the server keeps its copy.
- The early-rest tip only appears after a second strength set finished before its rest target. The first set no longer triggers it.
- The export sheet reads real session and set counts. The old hardcoded 1912-set fallback is gone.
