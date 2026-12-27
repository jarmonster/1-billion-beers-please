# Project rules

## Task delegation (large batches only)
Small tasks (under ~50 changed lines, or quicker to do than to specify): the main session does them directly, no hierarchy. For a large batch:
1. Break it down and rank subtasks from hardest to easiest; show that short hierarchy first.
2. Allocate:
   - **Hardest** (architecture, shared interfaces, geometry/shader, root-cause debugging, design calls) → Opus 5.6 (main session).
   - **Most of the work** (feature batches, props, rooms, UI) → an `agy` worker when the global rules allow it (files committed, one at a time). For several areas in parallel, or files with uncommitted changes: Sonnet agents (`model: "sonnet"`), one per area, each owning its own files exclusively.
   - **Exact edits** (known old→new text, moves) → main session inline; writing them out for an agent costs the same as making them.
3. Main session writes shared files/stubs first, then launches agents in parallel (background).
4. Checks are good, but not on Opus: agents verify their own work (headless parse plus a few screenshots). No Opus bug-check agent and no long Opus re-verification loops; delegate any extra check to Sonnet. The user does their own bug round.
5. Always set `model` on every Agent call (Explore/Plan included); without it they inherit Opus.

## Tech
- Godot 4.6.3: `/Applications/Godot.app/Contents/MacOS/Godot`. Parse check: `perl -e 'alarm 90; exec @ARGV' <godot> --headless --path . --quit-after 60 res://scenes/main.tscn 2>&1 | grep -iE "error|warn"`.
- **Tests must never take the user's focus, keyboard or mouse** (main session and agents): `--headless` for everything that needs no picture; screenshots only through `tasks/quiet/godot.sh [seconds] --path . …` (background, silent, same arguments as Godot). A normal window only when the user asks to open the game. Put this in every agent prompt.
- GDScript: explicit types when the RHS is a Variant; `preload` script references (global class cache is stale).
- Geometry rules: see `tasks/lessons.md`.

## Existing assets (reuse first)
- Before modelling anything (props, characters, held items, materials), read `docs/assets.md` and reuse what exists:
  `Catalog.make(type)`, the Character rig (`scripts/character/character.gd` + `templates.gd`), `prop.gd` helpers, shared materials.
- Every new asset goes into its catalogue module; then run `python3 tasks/assets.py` to refresh the index.
- Agent prompts always include: "read `docs/assets.md` first".

## Cost rules (same output, less compute)
- One fresh session per round (`/clear` after the user's bug round). State lives in `tasks/agent_brief.md`, memory and the plan file, not in a long conversation.
- Opus: no screenshots or whole large files (grep / offset reads); batch independent tool calls into one message; exact edits inline.
- Agent prompts point at plan sections instead of restating specs; plans stay terse; agents end with a report of at most 10 lines (done / not done / files changed).
- Plan mode: Explore agents on `haiku`, no Plan agent.
- Agents verify with the parse check plus at most 3 screenshots from `scripts/tools/shot.gd` (native 320×240); prompts name the exact files and functions.
- Usage per round: `python3 tasks/usage.py [session-id]`.
