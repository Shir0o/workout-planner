# Personal-use wiring audit

Date: 2026-10-24. Scope: the free, personal product. Coach, paywall, billing and
held edits are out of scope.

Status: fixed on `fix/personal-use-wiring`, except where noted. Each fix has a
test in `test/personal_wiring_test.dart` or an existing suite. Item 18 is
partial: the rest switch is honoured, notification delivery stays deferred to
#35. Item 23 is fixed in CI, not in this branch's local build.

## Highest impact

1. **History never downloads.** Fixed in the billing branch (`GET`/`DELETE /v1/sessions`). Finished sessions upload, but the app never
   reads them back, so a reinstall or a new phone shows an empty Calendar and
   Progress. Fixed after this audit: `GET /v1/sessions`, `DELETE
   /v1/sessions/:id`, `SyncService._pullSessions`, and
   `WorkoutViewModel.mergeServerSessions` with local tombstones.
2. **Finishing a workout does not advance to the next one.** Fixed: `finishWorkout` selects the next workout and resets focus. `finishWorkout`
   logs and resets but never sets `_selectedWorkoutIndex = _nextWorkoutIndex()`,
   so Today still shows the workout just done and labels it "next" until the app
   relaunches. Only the constructor calls `_nextWorkoutIndex`.
3. **Progression is reachable for one seeded lift on day one, then never.** Fixed: due flags come from the last logged session and the reminder interval, and an exercise tap opens a progress or swap choice.
   `canProgress` is only true in `SeedData`, is set false after one progression,
   and is never derived from logs or `progressionReminderWeeks`. Every other
   exercise tap opens the swap sheet, so `ProgressSheet` cannot be reached.
4. **The default FOCUS logger has no Finish and its main button undoes work.** Fixed: the button reads FINISH when every set is done and finishes the session.
   `logger_view.dart` shows the Finish bar only outside focus, and
   `completeCurrentFocusSet` calls `toggleSetCompleted` even when every set is
   already done, so the last set flips back to incomplete.
5. **Deleting a session used to leave the server copy.** Fixed with the
   session delete route, outbox op `deleteSession`, and the tombstone set in
   `LocalStorageService`.

## Daily friction

6. **Rest timer state dies with the process.** Fixed: rest state is part of `ActiveSession` and resumes from wall time; the timer shows REST DONE on every platform. `ActiveSession` has no rest
   fields, so an app kill mid-rest loses the countdown. On web the completion
   cue is only `HapticFeedback`, which does nothing, and it ignores the
   `restTimerCompletion` switch.
7. **ProgressSheet's REPS and SETS tabs are inert.** Fixed: each tab applies its own change, and the header comes from real history. The action always raises
   the weight. The header always claims "2 weeks at this weight · all reps hit",
   even before the first session.
8. **"Replace anyway" hardcodes Dumbbell bench press.** Fixed: the sheet has an editable replacement name prefilled from the selected variation. In
   `swap_guardrail_sheet.dart` it renames whatever lift it is to that, keeping
   the old load.
9. **"Start blank" dead-ends.** Fixed: an empty workout gets its own Today state with add-exercise and suggested-plan actions. The plan has one workout with zero exercises,
   and the empty-state CTA is unreachable because a plan and workout always
   exist. "Use suggested plan →" is not tappable.
10. **Import resets the block to week 1 and does not upload imported logs.** Fixed: exports carry `planStartedAt` and imported sessions are queued.
    `importBundle` sets `_planStartedAt = _now()` and only calls `_planEdited()`.
    The export does not include `planStartedAt`.
11. **The deload guardrail never fires.** Fixed: it uses the derived week, the card says due or overdue, and the dead action is now Dismiss. `hasSkippedDeload` reads the frozen
    `Plan.currentWeek` (always 1), and "Move deload to week 7" only dismisses the
    tip. The Progress card hardcodes week 6.
12. **No block rollover.** Fixed: Today shows a block-complete banner with Start next block, and the pushed plan carries the current week. `currentPlanWeek` clamps at `totalWeeks`, so week 12
    shows forever with no block-complete state. `Plan.currentWeek` is never
    written, so the server and AI always see week 1.
13. **lb users see kg meta after onboarding, import, plan switch, or an AI
    plan.** `_refreshPlanMeta` runs on load and on the unit toggle only. The
    seed and server meta strings are kg.
14. **Manual plans cannot set name, length, or citation.** Fixed: the new-plan dialog asks for all three, and plan edits during a workout show the blocking message. "+ New plan" always
    creates "My Plan", 12 weeks, "Custom Plan". Exercise taps during an active
    session open sheets that silently refuse the edit.
15. **Re-run Onboarding can replace the active plan without archiving.** Fixed: a re-run archives the old plan and the pushed flow pops on finish. It
    also never pops the pushed route, so it can be run twice.

## Smaller false claims or stubs

16. Progress "Add sets" only flips a local `_setsAdded` flag. No sets are added. Fixed: it adds one set to each hypertrophy lift.
17. Share to AI: "OPEN CLAUDE/CHATGPT" copies the question instead of opening
    anything, and connection status is hardcoded. Fixed: the action says COPY QUESTION and the tiles read real connections.
18. Notification preferences are stored but nothing delivers them (deferred to
    #35), and the rest switch is ignored by the haptic. Partial: the haptic now follows the switch; delivery is still #35.
19. Calendar shows one session per day, hiding a second workout. Settings'
    session count uses the browsed month, not this month. Fixed: each session gets a card, and the count uses today's month.
20. CSV export writes a constant `rir = 2` for every row. Fixed: the column is gone.
21. Delete-success says "Confirmation sent to <email>" for an anonymous device
    account with no email. Fixed: the line and the unused field are gone.
22. Edit Set cannot save actual weight and reps without marking the set done. Fixed: a Save button keeps the set open.
23. The CI web artifact is built without `API_BASE_URL`, so the only web build
    produced is the offline one and Playwright never covers sync. Fixed: CI passes the repository variable to the web build.

## Verified wired

- Set completion and resume, including kill and reopen (`ActiveSession`).
- Rest timer math (wall clock, stops at target).
- Past-day edits upload again after saving.
- Export JSON and CSV from real logs.
- Account delete, offline queue, and "keep data on phone".
- Plan week display from `planStartedAt` on Today, Plans, and Plan Details.
- AI plan pull, apply, and Undo.
