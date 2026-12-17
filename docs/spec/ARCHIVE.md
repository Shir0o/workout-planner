# Workout Planner — Project Handoff
Last updated: 2026-10-21. Read this first in any new session.

## 1. What this is
A **radically simple gym app, built for the owner's own use first** (the owner couldn't find an existing app that fit). It works like a normal strength-training logger. The twist: the user's own AI (Claude, Gemini, ChatGPT, any MCP client) can **create and edit plans** in the app over **MCP**. The app has no AI of its own.

Core flow: AI reads a source (podcast/video/article) → drafts a plan → user refines it in chat → AI writes the plan into the app via MCP → user trains with the in-app logger.

Guiding principles
- Personal use first; making money is secondary.
- As simple as possible. Competitors have too many features.
- MCP is a **Settings sub-feature**: copy the server URL/token, paste it into your AI.
- AI is for **plan generation and editing**, not set tracking. Logging happens in the app.
- Training principles from the source appear as **gentle, dismissible tips**, never hard rules.

## 2. Files
- `Workout Planner.dc.html`: design canvas, newest turn at top
  - **Turn 12 (current):** privacy: 12a Settings → Privacy (AI access list + revoke all, export, delete) · 12b export sheet (JSON default / CSV, built on phone) · 12c delete: keep data on phone (default) or erase everything + Apple billing note · 12d hold-to-delete 3 s · 12e deleted, data kept
  - **Turn 11:** push notifications: 11a lock screen v1 (new AI plan · plan edited summary · time to progress) · 11b rest timer live + 'go' alert · 11c Settings → Notifications (4 switches + quiet hours) · 11d later: coach + trial
  - **Turn 10:** remaining guardrails: 10a strength lift after isolation (editor) · 10b strength set before 3:00 rest · 10c many changes in one week (under AI card) · 10d skipped deload (short deload / move to wk 7 options) · 10e 2.5 kg step >5% (+1 rep preselected) · 10f back after 14+ days (start at 80%). Plus logger overlap fix in 2a/2c/3a.
  - **Turn 9:** 9a first launch (single screen: units + suggested plan / Connect AI / blank) · 9b notifications ask after workout 1 · 9c account sheet on Connect AI (Apple, Google, passkey, email) · 9d email (magic link default, password option) · 9e first set with blank weight · 9f Settings → Plans · 9g workout editor (rename, drag reorder, swipe delete) · 9h add exercise sheet · 9i Share to AI from a plan · 9j share extension (link from another app) · 9k Today, new AI plan arrived
  - **Turn 8:** coach plan, 1 option each: 8a Settings → Clients list · 8b client detail · 8c review client changes (keep/revert) · 8d invite · 8e client join invite · 8f client Settings → Your coach · 8g client Today (change applied + coach reverted) · 8h assign plan to many · 8i coach billing & seats · 8j remove/leave sheet · 8k coach Connect AI (all clients)
  - **Turn 7:** business screens, 3 options each. Paywall (shown only on tap Connect AI, feature comparison): 7a full table · 7b sheet · 7c stacked cards. Subscription: 7d trial active · 7e Pro active · 7f on Free. Trial end: 7g Today card · 7h expired before/now · 7i AI edit held after expiry
  - **Turn 6:** 6a Settings menu (Connect AI, Calendar, Progress, Plan + prefs: units, logger view, reminder interval, tips toggle) · 6b Calendar month grid w/ A/B/C labels + day preview · 6c Day log (read-only, Edit)
  - **Turn 5:** v1 core screens (static): 5a Today + AI change card w/ Undo · 5b empty state · 5c Settings → Connect AI (URL/token copy, per-AI read/write, revoke) · 5d finish summary
  - **Turn 4:** suggested plan + guardrails: 4a plan detail · 4b swap guardrail · 4c progress sheet (interactive 3/4/5%) · 4d Settings → Progress · 4e short on time
  - **Turn 3:** combined logger 3a (List / Chips / Focus toggle, long-press edit sheet, shared state, view saved in localStorage `wp-logger-view`)
  - **Turn 2:** logger options 2a list · 2b focus · 2c chips · 2d edit sheet (all approved and merged into 3a)
  - **Turn 1:** Today screen directions; **1a chosen** (dark athletic)
- `ARCHIVE.md`: this file

## 3. Visual system (from 1a)
- Background #0D0E0B · surfaces #151613 / #1A1B18 / #22231F · lines #22231F / #3A3B36
- Text #F2F2EC · muted #9A9B92 / #6A6B63
- **Lime #C8F25A = primary action + AI**
- **Amber #F2B84B (card bg #221D10, border #4A3D1C) = coaching tips / guardrails**
- Type: Archivo (display in uppercase at condensed width, font-stretch ~68%) + JetBrains Mono (labels, numbers, meta)
- Big rounded pill CTAs (58–72px), 14–20px radius cards, 390×844 phone frame
- Exercise role tags: STR (white), HYP (grey), ROT (lime), WU (outline)
- **Red #F2765A (bg #2A1611) = only for actions that can't be undone** (added turn 12)

## 4. v1 scope (current)
**Structure:** one main screen (Today). Everything else lives in Settings. No tabs.
- Today: today's workout only (no week strip). The AI card from 1a stays, but **AI changes apply instantly**; the card shows what changed + Undo.
- Empty state: "Connect your AI" + "Add workout manually".
- Plans: a list of workouts; pick one each session. Editable in-app (tap exercise → name, sets, reps, weight) and by AI.
- Exercises: free text, no images or videos.
- Units: kg/lb toggle. Offline-first logger.

**Logger (3a)**
- Views: List / Chips / Focus toggle, choice remembered
- Tap a set = done at planned weight/reps; long-press = edit sheet (−/+ steppers, 2.5 kg / 5 lb)
- Shows last session: faded "last: 80×6" + ↑↓ arrow
- Rest timer: manual start, **counts up**, shows the per-exercise target (e.g. 3:00), vibrates at the target, lock-screen / Live Activity
- Finish → summary: sets done, volume, PRs

**Progression**
- Set manually per exercise; no automatic rule
- One global reminder interval (1 or 2 weeks) → "Time to progress" tag in the logger + push notification
- Tap the tag → choose weight / reps / sets → pick +3 / 4 / 5%, rounded to the nearest plate (default 2.5 kg / 5 lb). Above 5% → amber warning (still allowed).
- PR = **estimated 1RM only**, Epley formula `w × (1 + reps/30)`, counted from sets of ≤5 reps

**Settings contains:** Connect AI (MCP) · Progress (weekly sets per muscle, upper/lower balance, deload countdown, e1RM list) · Calendar (tap a past day → that day's log) · Units · Privacy

**Privacy:** revoke AI access anytime · per-AI read/write scopes · full data export · delete account + data. Turn 12 decisions: export built on-device (works offline, no account needed), JSON default; delete = choose keep data on phone (default) or erase everything; hold 3 s to confirm; server erased when online, backups within 30 days; offline delete is queued and the confirmation/success copy says so; no account → Export and Erase local data show (local erase added for privacy compliance #89).

**MCP tools exposed:** read plan & history (incl. logged sets, so the AI can adjust future plans) · create/edit workouts · swap exercises · adjust load/progression · read recovery · export. Supported clients: Claude, Gemini, ChatGPT, any MCP client. Sources reach the AI by pasting a link in chat, plus an in-app Share-to-AI button. New or changed plans just appear in the app + push notification.

**Cut from v1:** coach plan · paywall/pricing · Apple Health / Health Connect / Strava / calendar sync · per-exercise source citations (plan-level only) · AI change log (Undo only) · locking a workout once started · cardio

## 5. Suggested plan (ships in v1): Full Body 3×/week
**Source (plan-level citation):** "Optimal Protocols to Build Strength & Grow Muscles", Dr. Andy Galpin, Huberman Lab Guest Series, Ep. 2 of 6 (Jan 2023). Confirmed from the transcript the owner pasted.
- YouTube (owner-provided): https://www.youtube.com/watch?v=Gu04f6aFuBY
- Official page: https://www.hubermanlab.com/episode/dr-andy-galpin-optimal-protocols-to-build-strength-and-grow-muscles

**Why full body (shown in-app):** miss a day and no muscle waits long · heavy lifts first · then volume at ~2 reps in reserve · balance push/pull/squat/hinge/rotation, one- and two-leg work, legs as many sets as upper body · tempo 3-1-1, warm-up sets don't count

**Structure:** 12-week block with the same exercises throughout; deload weeks 6 and 12. Strength = 4×4, 3–5 min rest, lift fast. Hypertrophy ≈ 2 RIR. Rotation every session. ~60 min.
- **A:** Warm-up 5–7 min + ramp-up sets · Back squat 4×4 · Bench press 4×4 · Chest-supported row 3×10 · Bulgarian split squat 3×10/leg · Cable woodchop 3×10/side
- **B:** Trap-bar deadlift 4×4 · Overhead press 4×4 · Lat pulldown 3×10 · Leg curl 3×12 · Landmine rotation 3×8/side
- **C:** Romanian deadlift 3×8 · Incline DB press 3×10 · Single-arm DB row 3×10/arm · Leg press 3×12 · Pallof press 3×10/side

Weekly sets: chest 7 · back 9 · shoulders 4 · quads 10 · hams/glutes 10 · rotation 9 → upper 20 / lower 20.
**Decision:** upper body stays under 10 sets on purpose (strength-first). The Progress tip suggests adding sets but is optional.

### Principles from the source
- Full transcript uploaded (uploads/transcript.txt). 4a principles completed: 10–20 hard sets/muscle/week, failure only occasionally, keep exercises 6–12 wks, +3–5% load / ~5% volume, 10–50% of sessions are "chaos management".
- Consistency beats intensity; sticking with it is the #1 predictor of results. Strength shows visible results in 4–6 weeks.
- Most common mistake: no progressive overload. Aim for ~3–5%/week in load or volume; light lifts need smaller jumps.
- 3-to-5 rule for strength/power: 3–5 days, exercises, sets, reps, minutes of rest.
- Hypertrophy: 10–20 working sets per muscle per week, near failure (~2 RIR), any rep range from about 4 to 30.
- Keep exercises 6–12 weeks (it takes ~3 weeks to learn a lift). Weekly micro-variations are fine (grip, bar, range of motion) — the conjugate approach.
- Too much sameness → overuse injuries; too much variety → no measurable progress.
- Plan in 6–12 week blocks; ~5 weeks of training, then a deload.
- Linear and undulating periodization work equally well.
- Warm-up: 5–7 min of dynamic movement; ramp-up sets on the first lift until it moves perfectly; later lifts need no separate warm-up unless the movement is new or very different.
- Tempo: 3-1-1 for strength (3 s lowering, brief pause, lift as fast as possible); 3-1-2 or 3-1-1 for size. Slower tempo = same growth with less weight.
- Intent: for strength, lift as fast as you can with control.
- Breathing: brace with air; breathe in before lowering, breathe out during or after the lift.
- Short on time: strength keeps the weight and halves the sets; hypertrophy goes lighter with shorter rest, "get to the burn".
- Full-body splits handle missed days best; legs aren't one muscle group.
- Coming back after a break: tendons lag behind muscle, so build up gradually. Muscle returns faster the second time.

## 6. Guardrails (amber tips, never blocking, always dismissible)
- Swapping an exercise before ~3 weeks → suggest a micro-variation (close grip, paused, incline, DB, bar type) [designed: 4b]
- Changing core exercises before 6 weeks (ideal 10–12)
- Progression > 5%/week [designed: 4c]
- A muscle group under 10 or over 20 weekly sets [designed: 4d]
- Upper vs lower imbalance [designed: 4d]
- Strength lift placed after isolation work (pre-fatigue is fine for hypertrophy) [designed: 10a]
- Starting a strength set before ~3 min of rest (STR only) [designed: 10b]
- Changing many exercises in one week (3+ changes) [designed: 10c]
- Skipping a deload [designed: 10d]
- On light lifts, the 2.5 kg step is > 5% → use smaller plates or add reps [designed: 10e]
- Coming back after a long break (14+ days → start at 80%) [designed: 10f]
- Every tip shows once per situation; all can be turned off in Settings → Tips
- "Short on time" mode [designed: 4e]

## 7. Business (screens designed in turn 7; not in v1 build)
- Expiry rule: nothing deleted · 1 active plan stays editable, extra plans read-only · AI connections paused · AI writes held as an inactive card (apply with Pro or edit by hand). Decided: on Free, AI keeps read-only access to logs (writes need Pro).
- Picks (turn 7): paywall 7b (sheet over Connect AI) · subscription states 7d/7e/7f · trial flow 7g → 7h, plus 7i for held AI edits.
- Pricing (designer's recommendation, overrides owner's earlier $3 / $24 picks): Free = manual logger + 1 plan, no AI · Pro = $4.99/mo or $29.99/yr, 7-day trial · Coach = $29.99/mo incl. 20 clients, then $1.50/client
- Coach plan: coach pays and clients get Pro free · clients can tweak, coach accepts/reverts · a client who leaves keeps plans + 7 days of Pro · same mobile app
- Coach decisions (turn 8): coaching lives in Settings → Clients (no new tabs) · client edits apply instantly, coach keeps/reverts (untouched = kept) · no in-app messaging · coach AI = one MCP connection, read/write all clients, picks client by name · clients keep their own AI; its edits count as client changes · coach cards are neutral grey (not lime/amber) · assign plan = independent copy per client, default "after current block" · pending invites don't use a seat · remove/leave: client keeps everything + 7 days Pro, coach + coach AI lose access
- Honest outlook: good personal tool / small side income, not a startup. The small audience of MCP-capable users and the risk of AI platforms or Apple/Google building this themselves are the main limits. Coaches are the best route to revenue.

## 8. Competitive notes
"No workout app has MCP" is **false**: GymLogic, Arvo, Pacelab, Workout Memory, Cora and Wellness Project already have it. Most are early or hobby-stage. Gaps nobody owns: source → plan with citations, a great in-gym logger, clear handling of AI edits, strength + cardio in one plan.

## 8b. Onboarding & plans decisions (turn 9)
- No account until Connect AI. Onboarding = one screen; units guessed from region. No quiz.
- Sign-in: Apple, Google, passkey, email magic link (default) or password.
- Push (turn 11): copy states what changed; AI edits = one summary per chat, sent 2 min after last change; time to progress at 07:00 on next session day; quiet hours on by default 22:00–07:00 (queued to 07:00, rest timer exempt); coach + trial alerts only if those features ship.
- Notifications: one custom ask after the first workout (AI changed plan · time to progress · rest timer lock screen); "Not now" never asks again.
- Suggested plan ships without weights; blank sets get filled on the first set (stepper starts at the empty bar, copies to the remaining sets).
- Exercise name suggestions only from your own history. Role sets the default rest (STR 3:00 · HYP 1:30 · ROT 1:00 · WU none).
- Share to AI sends only the question (and link); the AI reads data over MCP. Share extension intents: new plan · update current · pull out tips.
- A whole new AI plan doesn't auto-replace the active one: card on Today, default start = after the current block. Edits still apply instantly.

## 9. Known issues
- 2b overlap fixed (numbers shrunk to 120px, moved up). 2a bottom fade is intentional.
- The YouTube link wasn't checked directly (couldn't fetch it); the episode itself is confirmed from the transcript.

## 9b. MVP build decisions (2026-10-21)
Plan to remove mocks and ship a working v1 lives in `MVP.md`. Owner approved: AI connects via a secret token in the MCP URL (OAuth later) · anonymous device account on Connect AI (sign-in providers later) · server holds the plan with a version number, stale app pushes take the server copy · a new AI plan replaces the active one with Undo (after-current-block card later) · local storage stays shared_preferences JSON (SQLite later). Coach, paywall, push notifications, Live Activity and share extension are hidden behind a flag; each deferred item has a GitHub issue labelled `post-mvp`.

**D1 update (2026-12-16, #33):** AI apps now connect with OAuth 2.1 to `https://<host>/mcp` (discovery, dynamic client registration, PKCE). The account is still anonymous, so the consent page links the AI app to an existing connection: the user pastes the connection URL from Connect AI there (POST body, never a URL). Token URLs keep working as MCP endpoints behind `MCP_LEGACY_TOKEN_URLS` until the app shows the new flow; the app is given the token URL either way, to paste on the consent page. Details in `MVP.md` D1 and §4.4.

**Update (2026-12-17):** local storage moved to SQLite (#39 / #92); the old `shared_preferences` copy is removed after the verified import (#95).

## 10. Next steps (updated 2026-10-21)
**2026-10-21:** the MVP build (mocks removed, Worker backend, sync, Connect AI) is done per `MVP.md`. Remaining work is issues #33–#43 (label `post-mvp`), most urgently #40 (provision Cloudflare + deploy the Worker, then set the `API_BASE_URL` repo variable for releases).

Done: turn 12 (e privacy, awaiting review) · turn 11 (d push notifications, awaiting review) · turn 10 (f + g) · turn 9 (a, b, c: onboarding, plans editor, Share to AI; awaiting owner review) · turn 5 core screens · turn 6 Calendar + day log · turn 7 business · turn 8 coach (owner approved all 8a–8k and the designer's default choices, 2026-10-01).

**Screens still missing** (suggested order: d, e, then the prototype)
- (none; e done in turn 12, awaiting review)

**Polish**
- f, g done in turn 10 (awaiting owner review)

**Build**
- h. Merge everything into one clickable prototype
- i. Optional: handoff package for Claude Code
