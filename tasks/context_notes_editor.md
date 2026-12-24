# Handoff plan: 16 playtest notes + house editor tool + furniture catalogue

> Written for a **fresh Opus session**; the user asked to move off the long chat.
> After approval, the old session copies this file to `tasks/context_notes_editor.md`, updates memory, and the user runs `/clear`.
> Then they say: *"Execute tasks/context_notes_editor.md"*.

## Context
- **Project:** Godot 4.6.3 first-person PS1/PS2-style house-party game modelled on the user's real house. Location: `/Users/deerman/Desktop/projects/game`, no git.
- **Engine and rendering:** Jolt physics, 320×240 viewport stretched to a 1280×960 window.
- **How the house is built:** in code, by `scripts/house_builder.gd`, from data in `scripts/house_layout.gd` (`L`).
- **Interior finishes and furniture:** `scripts/interior/{living_room,bathroom,hallways,balcony,lights}.gd`. Each has a `static func build(h)` and is listed in `house_builder.INTERIOR`.
- **Outdoors:** `scripts/neighbourhood.gd`, which is night-time with stars and fog.
- **Feedback tool:** the `scripts/feedback.gd` autoload. F saves a note to `feedback/notes.json` and a screenshot to `feedback/shots/note_NNN.png`, and leaves a red dot.
- **The user's first play session left 16 notes.** They want all of them implemented.
- **They also want an in-game editor**, so they can sculpt the house themselves and place, move and recolour furniture. That includes the existing furniture and a new catalogue (tables, chairs, posters, beds, closets, white Teufel-style **Ultima 40** towers, a black AV receiver).

**User decisions**
- Note #9: the house grows **deeper toward the garden**. The north band (rooms against z = 0) goes from 5.7 m to 7.4 m deep, and the north facade moves 1.7 m north to z = −1.7. The street side, front door, driveway and street stay where they are.
- The editor is a **game scene**: a separate scene like the character preview, not a Godot editor plugin.
- The **existing furniture becomes movable**: it becomes catalogue items placed from data.
- **No Opus bug-check agent at the end.** The user does their own bug round later. Agents still run a quick headless parse of their own files.

## Workflow (memory: task-hierarchy-delegation)
1. Show the hierarchy below to the user.
2. Opus (the main session) does the hardest work. Sonnet agents (`model: "sonnet"`) do most of it, one per area and file set. Haiku (`model: "haiku"`) does trivial work.
3. Agents run in the background with exclusive file ownership.
4. At the end, launch the game and the editor for the user, and set the finished notes to `"status": "done"`, which hides their dots.

## Key technical facts for every prompt
- **Godot binary:** `/Applications/Godot.app/Contents/MacOS/Godot`.
- **Parse check:** `--headless --path <proj> --quit-after 60 res://scenes/main.tscn 2>&1 | grep -iE "error|warn"`.
- **Screenshots:**
  - Write a SceneTree script in the scratchpad that loads the scene, places a Camera3D and saves `root.get_texture().get_image()`.
  - Run it non-headless with `--fixed-fps 30`.
  - The character preview also supports `--shot=<png> --mode=lineup|anim|crowd --seed=N --focus=N --angle=R --time=T`.
  - PIL is broken (x86_64 build on arm64), so tile images with ffmpeg (`hstack`/`vstack`/`tile`, `flags=neighbor`).
- **GDScript rules:**
  - Give an explicit type whenever the right-hand side is a Variant (`for s in [-1.0, 1.0]` gives a Variant `s`).
  - Use `preload` for script references, because the global class cache is stale.
- **Geometry rules (`tasks/lessons.md`):** interpenetrate parts; never put coplanar faces of different materials together; keep mesh cells at about 1 m, because the affine PS1 warp distorts big triangles.
- **`house_builder` helpers:** `h._box(a, b, mat, collide := true)`, `h._flat`, `h._tri_mesh(tris, mat, collide)`, `h.tint(kind, color)` (gives a tinted material key), `h.mats`, `h.body`.
  - Materials are generated in `scripts/psx_textures.gd` (`T.DENSITY` keys).
  - `shaders/psx.gdshader` is lit with lambert shading and has a `tint` param.
- **Doors** (`scripts/door.gd`): `AnimatableBody3D` hinge that opens on proximity. Reuse that pattern for the bar hatch and the garage door.
- **Player** (`scripts/player.gd`): has first-person arms (`_build_arms`, `_animate_arms`). The spawn is set in `scenes/main.tscn`.
- **Reference photos:** `pictures/`.
  - Shrink HEIC files to JPEG ≤ 1600 px with `sips` into the scratchpad before viewing.
  - The aerial view is `pictures/Neighbourhood.PNG`.
- **Before starting:** snapshot `scripts/ scenes/ shaders/ project.godot data/` to `<scratchpad>/baseline4`, so diffs are possible.

## The 16 notes
Each note has text, `aim`, `room`, and a shot in `feedback/shots/`. **View each shot before implementing it.**

| # | Area | What the user wants |
|---|---|---|
| 1 | Balcony bar (1st floor) | Mirror the L so it closes against the wall. Add a hinged bar hatch that flips up vertically, so you can step behind the bar. |
| 2, 14 | Room 5 (1st floor) | Doorway narrower, with a glass door and a window to the right of it. |
| 14 | Balconies (both floors) | Both rooms onto the balconies are missing see-through glass door leaves (today they are only openings). |
| 3 | West facade, attic level (−0.1, 7.3, 9.1) | Odd geometry. Walls must be flush, and you must not be able to see where the lower walls end. |
| 4 | Living room (2nd floor) | Beams/planks a bit thicker. The ceiling should slope from the left (knee wall) up to the ceiling like a normal roof. |
| 5 | Bathroom (1st floor) | Window on the wall the user faced at (0.29, 4.27, 11.44). Sinks on the wall to the right: **2 sinks side by side and 3 mirrors side by side**. |
| 6 | Bathroom | Shower a bit wider, with a door. |
| 7 | Bathroom | Bath runs from the left wall to the shower wall. The room is too long from the toilet side to the window side, so make it shorter. |
| 8 | Bathroom | Toilet rounder. |
| 9 | Room 5 and the whole north band | +30 % deeper toward the garden on every floor, with the floors above and below and the balcony following. |
| 10 | Ground hallway | Fridge (looks perfect) moves to the corner wall at (13.08, 1.18, 5.76). |
| 11 | Ground hallway | Cupboard and the poster above it move to the wall at (9.1, 1.08, 5.76). |
| 12 | Entrance, outside | Add the ledge/canopy from the house photo (`pictures/outside_view.jpg`). It starts under the 1st-floor bathroom, sits above the front door and reaches slightly over the driveway. |
| 13 | Back garden | Make it 50 % of its current length. |
| 15 | Garage | Slightly taller, with a sectional garage door that lifts vertically and slides back under the ceiling (opens on proximity). |
| 16 | Player's first-person arms | Smoother, rounder hands. While running, the arms swing asymmetrically (alternating), not in sync. |

There is also a bug in `feedback.gd`: note ids are written back as floats (`1.0`). Cast them to int when loading.

## Architecture for the editor
- **Layout data becomes editable at runtime.**
  - `house_layout.gd`: change `const` to `static var` (callers keep using `L.X`).
  - Add `static func load_data()` and `save_data()` backed by `res://data/layout.json`. If the file is missing, the defaults apply.
  - Add `N` (north edge, now −1.7) and per-level heights through `L.base(i)` and `L.wall_h(i)`.
  - Remove the hardcoded `0` / `D` / `3.0` / `6.0` / `i * FLOOR_H` from `house_builder.gd`, the interior modules, `lights.gd`, `neighbourhood.gd` (lot hedges and garden) and `feedback.gd` (room lookup).
  - `house_builder` calls `L.load_data()` first and gets a `only_level := -1` filter, so the editor can show a single floor.
- **`scripts/layout_ops.gd`** (static, written by Opus) holds the geometry logic the editor calls:
  - `lines(scope)`: the draggable wall lines (axis, value, extents) for one level or for the whole building.
  - `move_line(axis, from, to, scope)`: moves every coordinate equal to `from` in walls, rooms, solids, slab pieces, stairwell, balcony, `W`/`D`/`N` and the roof profile. Openings keep their absolute position, clamped inside the wall. Rooms narrower than 1 m are rejected.
  - `set_height(level, h)` changes a level's height.

  This is how "walls automatically adjust" works: perpendicular walls that end on a moved line stretch or shrink with it. Building scope moves the line on every floor, so outer walls stay stacked.
- **Furniture becomes data.**
  - `data/furniture.json` holds a list of `{id, type, level, pos:[x,y,z], rot_y, color, size:[sx,sy,sz]?}`.
  - `scripts/furniture.gd` (`static build(h)`, added to `INTERIOR`) spawns `Catalog.make(type, color, size)` for each entry.
- **`scripts/props/catalog.gd`** has `const ITEMS := {type: {name, category, size, colorable}}` and `static func make(type, color, size) -> Node3D`.
  - Builders live in `scripts/props/<category>.gd`.
  - Furniture collides (a StaticBody3D with box shapes); decor (posters, mats, lights) doesn't.
  - Colour comes from the psx `tint` param.
- **The interior modules keep only finishes that belong to the room shell:** tiles and cladding, floor overlays, beams, the living-room shell. These are derived from `L` room rectangles, so they follow wall edits. All furniture code moves to the catalogue.
- **Editor scene** (`scenes/editor.tscn` + `scripts/editor/*.gd`):
  - **View:** an aerial camera at about 55° pitch, with orbit, pan and zoom. Toggles: Ground / 1st / 2nd / Whole building.
  - **Floor mode** builds only that level (`only_level`). The levels above are hidden, so it reads as a cut-away.
  - **Walls:** draggable handles on wall lines, snapping to 0.05 m. Dragging calls `layout_ops.move_line` with floor or building scope.
  - **Ceiling:** a height handle per floor that calls `set_height`.
  - **Rebuild:** the House node is rebuilt when a drag is released. A live ghost line is shown while dragging.
  - **Furniture panel:** catalogue by category. Click to place; drag to move on the floor; Q/E rotate by 15°; Delete removes; a colour picker sets the colour.
  - **Saving:** Ctrl+S, or automatically on exit. Ctrl+Z undoes (a stack of JSON snapshots).
  - **Launching:** "EDITOR" is added to the menu, or run `res://scenes/editor.tscn` directly.

## Hierarchy and owners

**Phase A: Opus (main session), sequential, before the agents start**
1. **Data refactor:**
   - Layout to static vars plus JSON.
   - `N` and per-level heights; remove hardcoded heights and edges everywhere.
   - `only_level` filter.
   - `layout_ops.gd`.
   - The `furniture.gd` loader and the `catalog.gd` interface with stubs.
   - Move the garage out of `house_builder` into a new `scripts/garage.gd`.
   - Run a headless parse and compare a screenshot before and after: the house must look the same apart from the intended changes.
2. **Structural notes:**
   - #9 north band ×1.3, with gables, roof, slabs and balconies following.
   - #3 flush west facade.
   - #12 entrance canopy.
   - #4 living-room sloped ceiling and thicker beams.
   - #2/#14 Room 5 doorway, glass door leaf, window to its right.
   - #14 glass door leaves at both balconies: a glass variant of `door.gd`.
   - #7 bathroom shorter: change the 1st-floor bathroom rectangle and its walls in the layout.
3. Write the initial `data/layout.json` (`save_data`) from the result.

**Phase B: all agents in parallel, started together after Phase A**

| Tier | Owner | Task | Files (exclusive) |
|---|---|---|---|
| Medium (core UI) | **Sonnet: Editor** | The editor scene as specified, using `layout_ops` and the furniture JSON. Add "EDITOR" to the menu. | new `scenes/editor.tscn`, `scripts/editor/*`; `scripts/menu.gd` (menu entry only) |
| Medium | **Sonnet: New catalogue** | Tables ×3 (dining, coffee, round bistro), chairs ×3 (wooden, office, armchair), posters ×4, beds ×3 (single, double, bunk), closets ×3, **Ultima 40 pair in white** (slim floorstanding towers about 1.05 m tall, 2 woofers + midrange + tweeter, plinth with spikes), **AV receiver** in black (display, big volume knob), all colourable. | new `scripts/props/{tables,chairs,posters,beds,closets,audio}.gd`, entries in `catalog.gd` (only that agent appends; the others send their entries to the main session to merge) |
| Medium | **Sonnet: Bathroom** | Move the fixtures to the catalogue (`props/bathroom.gd`) with the #5, #6 and #8 design changes: 3 mirrors, a wider shower with a glass door, a rounder toilet, and a bath that stretches through `size`. Keep the tiles in `interior/bathroom.gd`, derived from `L`. Write the bathroom placements into `data/furniture.json` per #5 and #7. | `scripts/interior/bathroom.gd`, new `scripts/props/bathroom.gd`, `data/furniture_bathroom.json` (main session merges it) |
| Medium | **Sonnet: Balcony bar** | Bar set to the catalogue. #1 mirrored L, closing against the wall, with a proximity hinged hatch that flips up. Shelf, mat and fairy lights become decor items. | `scripts/interior/balcony.gd`, new `scripts/props/bar.gd`, `data/furniture_balcony.json` |
| Medium | **Sonnet: Outdoors** | #13 back garden 50 % shorter (lot hedges, trees, sheds), adapted to the new north edge. #15 taller garage with a sectional door that lifts and slides under the ceiling on proximity. | `scripts/neighbourhood.gd`, `scripts/garage.gd` |
| Medium | **Sonnet: Player arms** | #16 smoother hands (more ring segments, rounded fingers/mitt) and alternating arm swing while sprinting. | `scripts/player.gd` |
| Trivial | **Haiku: Hallway** | Move the hallway/kitchen furniture (sideboard, whiteboard, wardrobe, radiator, rug, spots, fridge, cupboard, poster) verbatim into `props/hallway.gd`. Placements per #10 (fridge to the corner) and #11 (cupboard and poster to the other wall). | `scripts/interior/hallways.gd`, new `scripts/props/hallway.gd`, `data/furniture_hallway.json` |
| Trivial | **Haiku: Feedback** | Ids as int. | `scripts/feedback.gd` |

**Phase C: main session**
1. Merge the `furniture_*.json` files into `data/furniture.json` and the catalogue entries into `catalog.gd`.
2. Run a headless parse of `main`, `editor`, `menu` and `character_preview`.
3. Take a contact sheet of screenshots covering:
   - the house from the front and the back;
   - the bathroom;
   - the balcony bar;
   - the living room;
   - the garage;
   - the editor in floor mode and building mode;
   - the catalogue line-up.
4. Set notes 1–16 to `done` in `feedback/notes.json`.
5. Launch the editor, then the game, for the user.

## Verification
- The headless parse prints no errors for every scene.
- In the game:
  - The north rooms are deeper and the street side is unchanged.
  - Bathroom, bar, hallway, garage, canopy and the living-room ceiling match the notes.
  - Glass doors open.
  - The garage door lifts.
  - The arms alternate while sprinting.
- In the editor:
  - Dragging a wall in floor mode changes only that floor, and the walls attached to it stretch.
  - Building mode moves the outer walls on every floor and the roof follows.
  - The ceiling handle changes height.
  - Placing, moving, rotating and recolouring furniture works, including existing pieces.
  - Ctrl+S, then restarting the game, shows the edits.
  - Ctrl+Z undoes.
- The red dots for notes 1–16 are gone.
