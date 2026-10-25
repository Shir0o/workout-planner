# Workout Planner

An offline-first strength training logger designed for personal use first, with an optional subscription model for AI connectivity via MCP and coach client management. Plans are authored and refined by the user's external AI assistant (Claude, Gemini, ChatGPT) using primary-source citations, and executed in an ultra-fast, opinionated mobile gym logger.

## Language

### Workout Structure

**Plan**:
A multi-week strength program comprised of a collection of workouts, periodization structure, and source citations.
_Avoid_: Routine, program, schedule

**Workout**:
A single planned training session within a plan containing an ordered sequence of exercises (e.g. Workout A, Workout B).
_Avoid_: Split, session, routine day

**Exercise**:
A specific strength, hypertrophy, or rotational movement performed within a workout.
_Avoid_: Lift, movement, drill

**Exercise Role**:
The functional classification assigned to an exercise in the training protocol: STR (Strength), HYP (Hypertrophy), ROT (Rotation), or WU (Warm-up).
_Avoid_: Exercise type, category

**Set**:
A single bout of consecutive repetitions performed at a given weight or bodyweight.
_Avoid_: Round, rep group

**Repetition**:
A single complete execution of an exercise movement.
_Avoid_: Rep count

### Training & Progression

**Estimated 1RM (e1RM)**:
The theoretical maximum load a lifter can lift for a single repetition, calculated via Epley formula `weight × (1 + reps / 30)` for sets of 5 or fewer reps.
_Avoid_: Max, one-rep max, PR (unless explicitly an e1RM record)

**Plate Step**:
The minimum weight increment available for rounding and progressive overload jumps (defaults to 2.5 kg or 5 lb).
_Avoid_: Barbell increment, microload

**Deload**:
A planned lighter recovery week scheduled periodically within a block to facilitate neuromuscular recovery.
_Avoid_: Rest week, off week

**Coaching Tip**:
A gentle, non-blocking, dismissible guidance note surfaced based on evidence-based strength principles.
_Avoid_: Rule, warning, error, guardrail blocker

### AI Integration

**MCP Connector**:
The Model Context Protocol endpoint and bearer token enabling an external AI client to inspect plans, review workout history, and modify exercises.
_Avoid_: AI assistant, chatbot, LLM plugin

**AI Change Card**:
An immediate in-app notice displaying an AI modification with a one-tap Undo action.
_Avoid_: Diff view, approval prompt

**Source Citation**:
The primary research paper, podcast episode, or protocol reference from which the AI derived the workout plan (e.g. Galpin Ep. 2).
_Avoid_: Reference, link, source URL

### Business & Roles

**Free Tier**:
The default tier providing offline manual workout logging, one active plan, and read-only MCP access so an AI can read the plan and history.
_Avoid_: Basic, trial, freemium

**Pro Tier**:
The paid individual tier (\$4.99/mo or \$29.99/yr with a 7-day trial) that unlocks AI plan editing over MCP and unlimited plans. Free keeps read-only AI access.
_Avoid_: Premium, gold, paid plan

**Coach**:
A trainer who subscribes (\$29.99/mo) to sponsor Pro access for up to 20 clients and manage/review client training plans in the same mobile app.
_Avoid_: Trainer, instructor, admin

**Client**:
An athlete training under a Coach who receives complimentary Pro tier access, can tweak their plans, and whose changes can be accepted or reverted by the coach.
_Avoid_: Trainee, member, student
