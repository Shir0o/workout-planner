# Personal-use wiring audit

Date: 2026-10-24. Scope: the free, personal product. Coach, paywall, billing and
held edits are out of scope.

This is a read-only audit. Each item names the code that proves it. Fixes are
the smallest change that closes the gap, not designs.

## Highest impact

1. **History never downloads.** Finished sessions upload, but the app never
   reads them back, so a reinstall or a new phone shows an empty Calendar and
   Progress. Fixed after this audit: `GET /v1/sessions`, `DELETE
   /v1/sessions/:id`, `SyncService._pullSessions`, and
   `WorkoutViewModel.mergeServerSessions` with local tombstones.
2. **Finishing a workout does not advance to the next one.** `finishWorkout`
   logs and resets but never sets `_selectedWorkoutIndex = _nextWorkoutIndex()`,
   so Today still shows the workout just done and labels it "next" until the app
   relaunches. Only the constructor calls `_nextWorkoutIndex`.
3. **Progression is reachable for one seeded lift on day one, then never.**
   `canProgress` is only true in `SeedData`, is set false after one progression,
   and is never derived from logs or `progressionReminderWeeks`. Every other
   exercise tap opens the swap sheet, so `ProgressSheet` cannot be reached.
4. **The default FOCUS logger has no Finish and its main button undoes work.**
   `logger_view.dart` shows the Finish bar only outside focus, and
   `completeCurrentFocusSet` calls `toggleSetCompleted` even when every set is
   already done, so the last set flips back to incomplete.
5. **Deleting a session used to leave the server copy.** Fixed with the
   session delete route, outbox op `deleteSession`, and the tombstone set in
   `LocalStorageService`.

## Daily friction

6. **Rest timer state dies with the process.** `ActiveSession` has no rest
   fields, so an app kill mid-rest loses the countdown. On web the completion
   cue is only `HapticFeedback`, which does nothing, and it ignores the
   `restTimerCompletion` switch.
7. **ProgressSheet's REPS and SETS tabs are inert.** The action always raises
   the weight. The header always claims "2 weeks at this weight · all reps hit",
   even before the first session.
8. **"Replace anyway" hardcodes Dumbbell bench press.** In
   `swap_guardrail_sheet.dart` it renames whatever lift it is to that, keeping
   the old load.
9. **"Start blank" dead-ends.** The plan has one workout with zero exercises,
   and the empty-state CTA is unreachable because a plan and workout always
   exist. "Use suggested plan →" is not tappable.
10. **Import resets the block to week 1 and does not upload imported logs.**
    `importBundle` sets `_planStartedAt = _now()` and only calls `_planEdited()`.
    The export does not include `planStartedAt`.
11. **The deload guardrail never fires.** `hasSkippedDeload` reads the frozen
    `Plan.currentWeek` (always 1), and "Move deload to week 7" only dismisses the
    tip. The Progress card hardcodes week 6.
12. **No block rollover.** `currentPlanWeek` clamps at `totalWeeks`, so week 12
    shows forever with no block-complete state. `Plan.currentWeek` is never
    written, so the server and AI always see week 1.
13. **lb users see kg meta after onboarding, import, plan switch, or an AI
    plan.** `_refreshPlanMeta` runs on load and on the unit toggle only. The
    seed and server meta strings are kg.
14. **Manual plans cannot set name, length, or citation.** "+ New plan" always
    creates "My Plan", 12 weeks, "Custom Plan". Exercise taps during an active
    session open sheets that silently refuse the edit.
15. **Re-run Onboarding can replace the active plan without archiving.** It
    also never pops the pushed route, so it can be run twice.

## Smaller false claims or stubs

16. Progress "Add sets" only flips a local `_setsAdded` flag. No sets are added.
17. Share to AI: "OPEN CLAUDE/CHATGPT" copies the question instead of opening
    anything, and connection status is hardcoded.
18. Notification preferences are stored but nothing delivers them (deferred to
    #35), and the rest switch is ignored by the haptic.
19. Calendar shows one session per day, hiding a second workout. Settings'
    session count uses the browsed month, not this month.
20. CSV export writes a constant `rir = 2` for every row.
21. Delete-success says "Confirmation sent to <email>" for an anonymous device
    account with no email.
22. Edit Set cannot save actual weight and reps without marking the set done.
23. The CI web artifact is built without `API_BASE_URL`, so the only web build
    produced is the offline one and Playwright never covers sync.

## Verified wired

- Set completion and resume, including kill and reopen (`ActiveSession`).
- Rest timer math (wall clock, stops at target).
- Past-day edits upload again after saving.
- Export JSON and CSV from real logs.
- Account delete, offline queue, and "keep data on phone".
- Plan week display from `planStartedAt` on Today, Plans, and Plan Details.
- AI plan pull, apply, and Undo.
