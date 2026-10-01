# Workout Planner — Project Handoff
Last updated: 2026-09-30. Read this first in any new session.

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
  - **Turn 6 (current):** 6a Settings menu (Connect AI, Calendar, Progress, Plan + prefs: units, logger view, reminder interval, tips toggle) · 6b Calendar month grid w/ A/B/C labels + day preview · 6c Day log (read-only, Edit)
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

**Privacy:** revoke AI access anytime · per-AI read/write scopes · full data export · delete account + data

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
- Strength lift placed after isolation work (pre-fatigue is fine for hypertrophy)
- Starting a strength set before ~3 min of rest
- Changing many exercises in one week
- Skipping a deload
- On light lifts, the 2.5 kg step is > 5% → use smaller plates or add reps
- Coming back after a long break → build up gradually
- "Short on time" mode [designed: 4e]

## 7. Business (parked; not in v1)
- Pricing (designer's recommendation, overrides owner's earlier $3 / $24 picks): Free = manual logger + 1 plan, no AI · Pro = $4.99/mo or $29.99/yr, 7-day trial · Coach = $29.99/mo incl. 20 clients, then $1.50/client
- Coach plan: coach pays and clients get Pro free · clients can tweak, coach accepts/reverts · a client who leaves keeps plans + 7 days of Pro · same mobile app
- Honest outlook: good personal tool / small side income, not a startup. The small audience of MCP-capable users and the risk of AI platforms or Apple/Google building this themselves are the main limits. Coaches are the best route to revenue.

## 8. Competitive notes
"No workout app has MCP" is **false**: GymLogic, Arvo, Pacelab, Workout Memory, Cora and Wellness Project already have it. Most are early or hobby-stage. Gaps nobody owns: source → plan with citations, a great in-gym logger, clear handling of AI edits, strength + cardio in one plan.

## 9. Known issues
- 2b overlap fixed (numbers shrunk to 120px, moved up). 2a bottom fade is intentional.
- The YouTube link wasn't checked directly (couldn't fetch it); the episode itself is confirmed from the transcript.

## 10. Next steps (suggested)
1. ~~Today, empty state, Connect AI, finish summary~~ done (turn 5)
2. ~~Settings → Calendar + day log~~ done (turn 6)
3. Merge everything into one clickable prototype
- Full transcript uploaded (uploads/transcript.txt). 4a principles completed: 10–20 hard sets/muscle/week, failure only occasionally, keep exercises 6–12 wks, +3–5% load / ~5% volume, 10–50% of sessions are "chaos management".
