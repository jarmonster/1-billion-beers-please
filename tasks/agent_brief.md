# Shared brief for all agents (playtest notes + editor batch)

Project: Godot 4.6.3 first-person PS1-style house game at `/Users/deerman/Desktop/projects/game` (no git). 320×240 render stretched to 1280×960. House built in code by `scripts/house_builder.gd` from `scripts/house_layout.gd`.

## Rules
- **Only edit the files you own** (listed in your task). If you need a change elsewhere, say so in your final report.
- GDScript: explicit types whenever the right-hand side is a Variant (`for s: float in [-1.0, 1.0]`, `var x: float = arr[0]`). Use `preload` for script references (global class cache is stale; no `class_name` lookups).
- Geometry (read `tasks/lessons.md`): parts interpenetrate rather than just touch; never leave coplanar faces of different materials; cut big surfaces into ~1 m pieces (BoxMesh subdivisions or several boxes): the affine PS1 warp distorts big triangles.
- Never hardcode level heights or room edges: derive them from the layout API below. The house grew 1.7 m toward the garden: north edge is now `L.N = -1.7` (was 0).
- Parse check before finishing (macOS has no `timeout`):
  `perl -e 'alarm 90; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path /Users/deerman/Desktop/projects/game --quit-after 30 res://scenes/main.tscn 2>&1 | grep -iE "error|warn"` → must print nothing from your files.
- Screenshots (optional, to check your work; keep it to a few):
  `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --path /Users/deerman/Desktop/projects/game --fixed-fps 30 -s /private/tmp/claude-501/-Users-deerman-Desktop-projects-game/ec6484bb-eb5b-480a-a466-319ca23d8be5/scratchpad/shot.gd -- <SCRATCH>/<yourname> "x,y,z,yaw_deg,pitch_deg" ...` writes `<yourname>_0.png`, `_1.png`... (1280×960). Yaw 0 looks toward −z, yaw 90 toward −x, yaw −90 toward +x, 180 toward +z. Ignore the "Identifier not found: Settings" error from that script. PIL is broken; tile images with ffmpeg (`hstack`/`vstack`, `scale=480:360`) and view the result. `<SCRATCH>` = `/private/tmp/claude-501/-Users-deerman-Desktop-projects-game/ec6484bb-eb5b-480a-a466-319ca23d8be5/scratchpad`.
- Old playtest notes (F notes, removed in round 38): `feedback/notes.json` (text, camera, yaw, aim, room) and `feedback/shots/note_NNN.png`. View the shots for your notes before implementing (scale them down with ffmpeg first).
- Reference photos: `pictures/` (shrink HEIC/JPG with `sips -Z 1000 in --out <SCRATCH>/x.jpg` before viewing).
- Final report: ≤ 150 words: files changed, anything the main session must do.

## Layout API: `const L = preload("res://scripts/house_layout.gd")`
- Static vars: `X0` (west edge, 0), `W` (east, 18), `N` (north, −1.7), `D` (south/street, 14.85), `HEIGHTS` (per level floor-to-floor, 3.0 each), `STAIRWELL`, `BALCONY` [14.175, −1.7, 18, 5.7], `SLAB_PIECES`, `ROOF` (gambrel profile [x, y] pairs), `GABLE_WINDOWS`, `LEVELS` (each: `rooms` {name: [x1, z1, x2, z2]}, `solids`, `walls` [x1, z1, x2, z2, mat, [[t_from_start, width, kind]...], opt height]). `OPEN` = opening kinds {kind: [bottom, top]}.
- `L.base(i)` floor y of level i (0, 3, 6). `L.wall_h(i)` interior wall height (2.8). `L.level_at(y)`. `L.room(level, name)` → [x1, z1, x2, z2]. `L.load_data()`, `L.save_data()`, `L.to_dict()`, `L.from_dict(d)` (data/layout.json).
- Level 0 ground, 1 first floor, 2 attic (walls rise into the sloped roof).

## House node `h` (house_builder.gd, `extends Node3D`) helpers
`h._box(a: Vector3, b: Vector3, mat_key: String, collide := true)`, `h._flat(poly2d, to3: Callable, mat, collide)`, `h._tri_mesh(tris, mat, collide)`, `h.tint(kind, color) -> String` (tinted material key), `h.mats` (material dict; keys from `scripts/psx_textures.gd` `T.DENSITY`, plus "glass"), `h.body` (StaticBody3D), `h._roof_y(x)`, `h.shows(level) -> bool` (**interior modules must skip levels where this is false**: the editor builds single floors via `h.only_level`), `h.furniture` {id: node}. Interior modules: `static func build(h)` listed in `house_builder.INTERIOR`. Doors: `scripts/door.gd` (AnimatableBody3D leaf with `sync_to_physics`, opens on player proximity; `setup(opening, height, wall_th, mat, glass_mat = null)`); reuse that pattern for anything that animates.

## Furniture catalogue (data-driven, movable in the editor)
- `scripts/props/catalog.gd`: `Catalog.items()` → {type: {name, category, size, colorable, color, solid}}; `Catalog.make(type, color = null, size = null) -> Node3D`. Read its header.
- Each category module `scripts/props/<category>.gd` declares `const ITEMS := {type: {"name": ..., "size": Vector3(w, h, d), "colorable": bool, "color": Color(...), "solid": bool}}` and `static func build(type: String, p: Prop) -> void` (`const Prop = preload("res://scripts/props/prop.gd")`). Stubs exist; replace them.
- Builders use `p` (`scripts/props/prop.gd`): `p.box(a, b, kind, tint, collide)`, `p.cyl(foot, r_bottom, r_top, h, kind, tint, sides, collide)`, `p.ball(centre, radii, kind, tint)`, `p.tris(arr, kind, tint)`, `p.mesh(mesh, kind, tint, xform)`, `p.add_collider(centre, size)`, `Prop.mat(kind, tint)`, `p.root` (add lights/animated nodes here), `p.color` (multiply into colourable parts), `p.size` (stretch to it), `p.solid`. Local frame: origin = floor footprint centre, +y up, **front faces +z**. Wall decor (posters, mirrors): back at local z = 0, placed with pos.y = height above floor.
- Placements: `scripts/furniture.gd` reads `data/furniture.json`, or (while that doesn't exist) merges all `data/furniture_<area>.json` part files. Entry: `{"id": int, "type": String, "level": int, "pos": [x, y_above_level_floor, z], "rot_y": degrees, "color": "#rrggbb" or null, "size": [w, h, d] or null}`. rot_y 0 = front faces +z (south), 90 = faces +x... careful: Godot rotation.y = +90° turns +z into +x. Use your id range.

## Round 3 contracts (read the section relevant to you)
- **Furniture JSON** `data/furniture.json` is shared: edit only your own entries (new ids: interiors agent 300+, bathroom agent 400+). If an Edit fails because the file changed, re-read and retry.
- **Interact**: the player (E key or left click) raycasts 2.5 m from the camera, hitting bodies and areas; the collider, or its nearest ancestor that has `interact()`, gets `interact()` called. Interactive props need a small StaticBody3D or Area3D collider.
- **Character API** (`scripts/character/character.gd`, `const Character = preload(...)`; one-shots emit `action_finished(name)` and are ignored while `busy()`):
  `pick_up(obj)`, `cheers()`, `put_down(at := Vector3.INF)` (world point or floor; item joins group "empties"), `grab(kind)` ("beer"/"cigarette" appears in the right hand as `held`), `drink()`, `light_up()` (cigarette in left hand as `held_l`), `smoke_puff()`, `drop_cigarette()`, `punch(target)` (signal `punch_landed(target)` at contact), `get_hit(from: Vector3)` (stagger + knockback, interrupts), `set_talking(on)`, `set_dance(level 0..5)`, `face(p)`, `move_dir` (world m/s), `held`, `held_l`, `talking`, `dance_level`.
- **Player**: `get_hit(from: Vector3)` (knockback, camera shake, arm flinch).
- **Crowd**: guests are in group "guests"; `door.gd` opens for "player" and "guests". Static nav geometry = group "nav_src" (house body + furniture roots).
- **Roof** (`scripts/layout_ops.gd`): `roof_surface_count()`, `roof_surface(i) -> {"angle": deg, "offset": m}`, `set_roof_surface(i, angle_deg, offset, mirror := true) -> bool` (false = rejected, unchanged). Edits `L.ROOF`; rebuild the house to see it.

## Round 5 contracts (crowd v2, property bounds)
- Crowd = `HEROES` (6, full Character + Brain, crowd.guests) + `EXTRAS` (54, no nodes): `scripts/crowd/field.gd` simulates them as a fluid (per-level walkable grid from the navmesh, attractor distance fields, SPH-like pressure; dwell then retarget), `scripts/crowd/extras.gd` draws them (one MultiMesh; `setup(n, rng)`, `set_extra(i, pos, yaw, anim 0 idle/1 walk/2 dance, amount)`).
- `crowd.slow_factor()` slows the player in dense crowds; doors open for extras via `crowd.field.nearest_extra(p, r)`.
- Game area = the property (house, garage, driveway, gardens up to the hedges/street fence): `house_builder.solid` is false only while the neighbourhood is built (visual only); `_bounds()` closes the driveway gap.
- Static geometry is batched per material (`house_builder.add_mesh`, `_commit()` at the end of `_ready`); never keep references to builder meshes.
- Wall items: catalogue `"wall": true` → editor snaps them to wall faces (`catalog.is_wall/wall_y`).

## Round 6 contracts (read with docs/assets.md)
- **Rooms** `scripts/rooms.gd` (static; key "lvl:name", "" = outside):
  - Constants: `LOCKED` (0:Room 1/2/3, 0:Kitchen, 1:Room 4/6/7, 2:Room 8), `PARTY` (1:Room 5, 2:Living room), `PROPERTY` rect.
  - Helpers: `room_at(p)`, `rect(key)`, `centre(key)`, `is_locked`, `is_party`, `is_bathroom`, `is_balcony`, `open_to_guests`.
- **Catalogue:**
  - New modules: `props/dj.gd`, `props/games.gd`, `props/jobs.gd` (stubs, owned by agents B/E/F2).
  - An item may carry `"wall_y"`, so there's no need to edit catalog.gd.
  - Placed furniture is in group `furniture`, with meta `type` and `fid`; `house.furniture[id]` → node.
- **Crowd** (`get_tree().get_first_node_in_group("crowd")`):
  - Spots and queries:
    - `spots(kind)`, kinds: drink, table, dance (party rooms whose party is on), smoke (balconies + garden), garden.
    - `nearest_spot(kind, from)`, `random_point(lvl)` (only rooms open to guests), `point_in(key)`, `reachable(p)`.
  - Density: `room_counts()`, `densest_room_near(p, exclude="") -> {key, pos, count}`.
  - Party: `party_on(key)`, `set_party(key, on)`.
  - Bathrooms:
    - `toilets() -> [{key, toilet, pos}]`, `bathroom_occupied(key)`, `clogged(key)`, `set_clogged(key, on)`.
    - `reserve_bathroom(hero) -> {key, toilet: Vector3} | {}`, `release_bathroom(hero)`, `bathroom_locked(key)` (the door stays shut).
  - Field (extras, `crowd.field`): `customers(at, r) -> Array[int]` (extras waiting at a drink spot), `hold(i, on)`, `release(i)`, `extra_pos(i)`.
- **Jobs** `scripts/jobs/jobs.gd` (node Jobs in main, group `jobs`):
  - Data: `JOBS` id → [number, title], `active`, signals `changed` and `completed(id, ok)`.
  - Lifecycle: `register(id, module)`, `start(id)`, `set_step(id, text, where)`, `complete(id, ok)`.
  - Minigames: `play(game_id, ctx) -> Node` (await `finished`), `busy`.
  - Modules load from `MODULES` names (`scripts/jobs/<name>.gd`). Module interface: `setup(jobs)`, `random`, `can_start(id)`, `start(id)`.
  - CLI: `--job=<id>`, `--no-events`.
- **Hotspot** `scripts/jobs/hotspot.gd`:
  - `Hotspot.make(parent, size, offset, callable, hint)`: an Area3D on layer 10. The player's E/click raycast calls it.
  - `hint` is shown by the HUD.
- **Player:** `hold(node, at, scale)`, `held`, `take() -> Node3D`, `frozen`.
- **Minigames** `scripts/minigames/<id>.gd` `extends "res://scripts/minigames/minigame.gd"`:
  - Interface: `begin(ctx)` (call super), `end(ok)`, `result`, `overlay`, `capture_mouse`, `make_world()`, `make_label()`.
  - Esc aborts.
  - Test menu: `scenes/minigames.tscn` (`-- --minigame=<id>`). Ids: unclog, pour, beer_pong, rage_cage.
  - `Feedback.minigame` is set while one runs.
- **Crowd v3 (round 6):**
  - Extras = 8 baked Character looks (`extras.gd`: part-transform animation texture + psx_char shader; 8 MultiMesh draws).
  - `field.gd`: L0 grid covers the property. Attractors exist on every level, and extras take the stairs via navmesh "portals".
  - Hang targets are weighted by room head count. Locked rooms and bathrooms are not walkable, and spawns are reachability-filtered.
  - Jobs start with `--job=<id>` once the crowd is ready.

## Round 7 contracts (plan: ~/.claude/plans/partitioned-marinating-koala-of-06c2c6d6-bdc1-4a46-8d84-354036cbab50.md)
- **Table games:** `scripts/games/table_game.gd` (base, read its header), `ball.gd`; `scripts/minigames/table_minigame.gd` + `aim.gd` = the player side. `beer_pong_job.gd` spawns one game per placed table. NPC players: group `table_players`.
- **Character:** `throw_ball(target)` + signal `ball_released(from)`, `drink_cup()`, `make_item("beer"|"long_drink"|"cup"|"cigarette")`.
- **Player:** `sit(at, look)`, `stand()`, `throw_anim()`, `drink_anim(kind)`, `hold_two_handed(node, no_sprint := false)`, `take()`, `held`; bar items carry meta `item` = "beer" / "long".
- **Field:** `call_to_bar(at, n)` sends free extras to the drink attractor nearest `at`.
- **Catalogue** `props/storage.gd`: `shelf_beer`, `shelf_bottles`, `garage_cupboard`, `beer_crate`, `bottle_box`, `cig_pack` (sizes fixed; already placed in `data/furniture.json`, which no agent edits).
- **Bar** `bar_l` 2.2 x 1.77 m, rot 180: local +z = guests (world north), local +x end = house west wall, local z = -0.885 = south wall (both 1 cm inside the wall).
- Screenshot folder: /private/tmp/claude-501/s/456228633121/scratchpad/<yourname>.


## Round 11 contracts (plan: ~/.claude/plans/partitioned-marinating-koala-of-06c2c6d6-bdc1-4a46-8d84-354036cbab50.md)
Six agents work in parallel on one tree. **Edit only your own files.** A parse error in a file you do not own is someone's work in progress: wait a minute and retry, never fix it. Call methods of nodes other agents write dynamically (untyped `Node` variables) and guard with `has_method` / null checks. Copy your own files to your scratch folder before rewriting them (no git).
Scratch folder: `/private/tmp/claude-501/s/456228633121/scratchpad/<yourname>/`. Screenshots: `scripts/tools/shot.gd` (read its header), at most 3. Every Godot run: `perl -e 'alarm 90; exec @ARGV' ... --quit-after N`. Stop only processes you started, by pid.
- **Party** `scripts/party/party.gd` (group `party`; read it first): `event("name")` moves the meters (EVENTS table; never put amounts elsewhere), `add(meter, amount)`, `set_meter`, `drunk` / `fun` / `danger`, `stats`, `stage`, `take_stage(name) -> bool`, `leave_stage(name)`, signals `changed(meter, amount)`, `limit(meter)`. Jobs done and games won are reported by party.gd itself through `jobs.completed`.
  - Stage names: `talk`, `fight`, `police`, `blackout`, `ending`. `talk_job` holds "talk" from the approach until everything that follows (table game or fight included) is over.
- **Jobs** `scripts/jobs/jobs.gd`: header documents the helper interface (`helper_tasks`, `helper_begin/step/finish/fail` in modules; `jobs.helper_tasks()`, `helper_begin(id, who)`, `helper_step(id, i)`, `helper_end(id, ok)`, `claimed`, `age(id)`).
- **Character** round 11 section at the end of `character.gd`: signatures are final. `template` = the look, `Templates.POLICE` (Array of 2) and `Templates.FLATMATES` (Dictionary "Jonas" / "Lena" / "Marek" -> template) come from agent A; use `Templates.get_script_constant_map()`-safe access only if they are missing at parse time.
- **Crowd** (agent C):
  - `crowd.leave(n)`, `crowd.arrive(n)`, `crowd.leave_all()` (heroes, extras, flatmates, table players and DJs walk out to the street end of the driveway), `crowd.head_count() -> int`, `crowd.street_exit() -> Vector3`.
  - `crowd.flatmates` = node of `flatmates.gd`: `list() -> [{"name", "note", "busy": bool, "char"}]`, `send(name, task) -> bool` (calls jobs.helper_begin / step / end), signal `report(name, task_id, what)` with what = "going" / "done" / "failed".
  - Brain: `approach_player(cb: Callable)`: walks to the player, `pull_in`, then `cb.call(true)`; `cb.call(false)` if it cannot reach them within 20 s. The hero then stays put facing the player until `end_talk()`. `is_flatmate` bool. `hold_still(on)` = freeze the mind (fight, table game).
- **Player** (agent B): `look_at_point(p: Vector3, secs := 0.4)` turns the view smoothly (also while frozen), `tug(from: Vector3)` = the arm-grab jolt, `show_arms(on)`, `drunk_k() -> float` 0..1 (0 below 20 drunk), `phone(on)` = left arm raised pose (skip it if a cigarette is in that hand).
- **Conversation minigame** (agent E) `jobs.play("talk", ctx)`, overlay: ctx `{"npc": Character, "name": String, "intro": String, "rounds": [{"line", "q", "answers": [4], "right": int, "good", "bad"}], "stop_on_wrong": bool}`; result `{"right": int, "wrong": int}`; or with `"ask": {"line", "answers": [2]}` a single request, result `{"choice": int}`. Esc = walking away: `finished(false)`, `result.quit = true`. `static func pick_set(kind) -> Dictionary` returns a random ctx from `data/talk.json` (kinds acquaintance, aggressive, police; friend and drunk hold request lines), no repeats until all were used.
- **Fight** (main session) `jobs.play("punchout", {"npc": hero, "style": "jab" / "slow" / "wild"})`: finished(won). It reports fight_won / fight_lost to Party itself.
- **Table game challenge** (agent B): `table_game.challenger(template)` before `jobs.play("beer_pong" / "rage_cage", {"game": g})`; `challenger({})` restores. Agent E finds the running games in `jobs.get_node("beer_pong_job")._games` / `rage_cage_job` (table -> TableGame).
- **Police / endings** (agent G): `Catalog.make("police_car")` (module `props/vehicles.gd`, you also register it in `catalog.gd`), `party.get_node("ending").show_ending("WASTED" / "BUSTED")`.
- **HUD** (agent D): `hud.flash(text, secs)`, `hud.phone_open: bool` in `jobs.get_node("phone").open`.
- Player's keys taken: WASD, Shift, Space, E, C, V, P, F, F3, F6, N, Esc; Tab = phone.

## Round 12 contracts (plan: ~/.claude/plans/partitioned-marinating-koala-of-06c2c6d6-bdc1-4a46-8d84-354036cbab50.md)
Seven agents (A-G, sections of the plan) in parallel on one tree. **Edit only your own files.** A parse error elsewhere is work in progress: wait and retry, never fix it. Call other agents' methods dynamically with `has_method` guards. Everything in the "Round 11 contracts" still holds unless changed here. The project is private; nothing goes online. Scratch: `/private/tmp/claude-501/s/456228633121/scratchpad/<letter>/`. Never kill Godot processes you did not start (the user may be playing): stop yours by pid. Bound every run (`perl -e 'alarm 90; exec @ARGV'` + `--quit-after`).
Ownership: A `character/character.gd`, `character/templates.gd` | B `props/kitchen.gd`, `interior/kitchen.gd`, all of `scripts/interior/`, `door.gd`, `rooms.gd`, `house_builder.gd`, the catalogue file, `data/furniture.json`, `docs/house_interior.md` | C `crowd/crowd.gd, brain.gd, tasks.gd, flatmates.gd` | D `crowd/field.gd`, `jobs/bar_shift_job.gd, pickups_job.gd, restock_job.gd, shots_job.gd`, `props/shots.gd` | E `jobs/phone.gd, hud.gd`, `data/messages.json` | F `jobs/door_shift_job.gd, talk_job.gd`, `minigames/door_check.gd, talk.gd`, `data/profiles.json, talk.json` | G `jobs/puke_job.gd, couple_job.gd`, `minigames/aim.gd, pour.gd`, `player.gd`. Main session: party.gd, sound.gd, volume.gd, window.gd, jobs.gd, debug.gd, punchout.gd.
- **Party** (done, read it): new meter `stress`, `focus()` (green-zone factor), new events (`shot, door_shot, puff, scold, unserved, door_good_in/out, door_bad_in/out`). party.gd itself books job rewards (`own_job` / `helped`), and polls `crowd.inside_smokers()`, `player.smoking_inside()`, group `kitchen_door` `.unlocked`, `bar_shift_job.queue_wait()`, blocked bathrooms (ids `unclog`, `couple`). Do not book these twice.
- **Sound** `party.get_node("sound")`: `sfx("knock"/"door"/"window"/"message"/"clink"/"lock", at)`, signal `too_loud(room_key)`, `volume[key]`, `set_volume`. **Windows**: group `windows`, `open`, `set_open(on)`, `key` (room), `at` (floor point in front).
- **Jobs** (done): ids `puke`, `couple`, `door_shift`; signal `started(id)`; `acked[id] = true` = "On it"; `by_helper`.
- **Character** (A), one-shots like the existing ones (`busy()` while running): `puke()`, `knock()`, `shot()`, `wipe(secs := 2.0)`, `embarrassed()`. `Templates.FLATMATES` keys: Juan, Sophia, Katharina, Sophie, Caro, Johannes, Pia.
- **Kitchen** (B): the framed door is in group `kitchen_door`: `unlocked: bool`, `set_unlocked(on)`, `centre`; it owns its hotspot (needs `player.keys.has("kitchen")`, else hint "Locked. Where is the key?") and turns its blocker body off while unlocked. Its nav blocker stays in the bake, so the kitchen floor is a navmesh island. Key pickup sets `player.keys["kitchen"] = true`. Group `trash_cupboard`: node with `open`, E opens it, E again gives the player a `trash_bag` through the normal held-item API. Items `trash_bag`, `trash_bag_full`, `wheelie_bin` (furniture entry on the driveway near the garage door, not in the way of cars, people or errands), `kitchen_key`. `0:Kitchen` stays in `Rooms.LOCKED` for guests' wandering.
- **Crowd** (C): `inside_smokers() -> int`; `kick_out(hero)` (walks to the street, gone for good, lowers head count); `add_guest(template: Dictionary, meters: Dictionary) -> Character` (spawns at the street, does nothing until told); on every brain: `walk_to(p: Vector3, cb: Callable, face := Vector3.INF)` (cb(true/false), then stays put) and `free_mind()` (normal guest life from now on); `pick_hero(kind) -> Character` with kind "drunk"/"aggressive"/"any" (near nobody's job, not gone, not busy); `couple_start(room_key) -> bool` (two heroes walk into that bathroom and lock it; emits signal `couple_ready(room_key)`), `couple_end()` (door opens, both come out, `embarrassed()`), `bathroom_door(room_key) -> Vector3` (floor point outside the door).
  - `flatmates`: `list()` = only Juan, Sophia, Katharina; `everybody() -> Array` of all 7 names; `character(name)`. `send(name, task)`: a task may carry its own callables `"on_stop": func(i)`, `"on_done": func(ok)`; then jobs.helper_* is not called. `station(name, at, face, cb) -> bool` puts a flatmate at a place until `unstation(name)` (busy meanwhile).
- **Bar** (D): `queue_wait() -> float` (s the first guest in line has waited, 0 if none), `bar_help(name, mode) -> bool` mode "help" / "takeover" / "stop", `helper_mode() -> String`. Restock tasks "beer" and "long drinks" are separate entries of `helper_tasks()` whenever stock is below full. Shots: `Catalog` type `shot_glass` in new module `scripts/props/shots.gd` (B registers the module in the catalogue; `items()` like the other prop modules).
- **Phone**: `message(from: String, text: String)`, `announce(job_id)`, `show_chat(who)`; `open`. One group chat, see lessons "Phone (round 21)". Everybody may send through it; E writes the texts for all jobs, `too_loud`, flatmate reports.
- **Confrontation** (F): `jobs.get_node("talk_job").confront(hero) -> bool`: the hero walks up, aggressive talk, then the fight. D (unserved) and F (turned away) use it. `talk` ctx takes `"time"` (answer seconds, number or one per round); F also shortens police's via that default (kind police 8 s).
- **Player** (G): `smoking_inside() -> bool`, `drink_shot()` (view-model toast and gulp), `knock()` (view-model knock), `keys`. Held items as now (`held`, existing take/put API).

## Round 14 contracts (plan, read your section AND "My assumptions": ~/.claude/plans/partitioned-marinating-koala-of-06c2c6d6-bdc1-4a46-8d84-354036cbab50.md)
Five agents (A-E) in parallel on one tree. **Edit only your own files.** A parse error elsewhere is work in progress: wait a minute and retry, never fix it. Call other agents' methods with `has_method` / `get()` guards so your part runs before theirs exists. Scratch: `/private/tmp/claude-501/s/456228633121/scratchpad/r14_<A-E>/`. Read `docs/assets.md` first, reuse props. Never edit `data/furniture.json`, `data/layout.json`, `tasks/agent_brief.md` or `feedback/`; never write to the user's `music/`, `sounds/`, `sound_effects/`.
Checks: parse check + own headless test scripts (`-s x.gd`, set `current_scene`, `--fixed-fps 30`, always `perl -e 'alarm 55; exec @ARGV'`), independent runs in parallel but at most 3 Godot processes at once; at most 3 screenshots. Stop only processes you started. Final report: at most 10 lines (done / not done / files changed / anything unverified).

**Ownership**
- A: `scripts/player.gd`, `scripts/jobs/inventory.gd` (new, already in MODULES), `scripts/jobs/pickups_job.gd`, `scripts/jobs/hud.gd`, `scripts/jobs/hotspot.gd`, `scripts/jobs/shots_job.gd`
- B: `scripts/crowd/flatmates.gd`, `scripts/crowd/tasks.gd`, `scripts/crowd/crowd.gd`, `scripts/jobs/phone.gd`, `data/messages.json`, `scripts/props/kitchen.gd`, `scripts/door.gd`, `scripts/jobs/puke_job.gd`
- C: `scripts/jobs/door_shift_job.gd`, `scripts/minigames/door_check.gd`, `data/profiles.json`
- D: `scripts/minigames/punchout.gd`, `scripts/jobs/talk_job.gd`, `scripts/minigames/talk.gd`, `scripts/crowd/brain.gd`, `scripts/character/character.gd` (only if a new fight move needs it)
- E: `scripts/jobs/bar_shift_job.gd`, `scripts/jobs/restock_job.gd`, new `scripts/jobs/{posts,tidy,fridge}_job.gd` (already in MODULES)
- Main session: everything else (`party/*.gd`, `jobs.gd`, `debug.gd`, `receiver_job.gd` ...). Done already, read them: `party.gd`, `jobs.gd`.

**Shared state (done)**
- `jobs.key_at`: where the ONE kitchen key is: `"fridge"`, `"player"` or a flatmate's name. Change it only with `jobs.move_key(to)`; it keeps `player.keys["kitchen"]` in sync and emits `key_moved(to)`.
- `jobs.locked` (bool): C sets it true for the whole shot shift. While true: no phone (B), no inventory (A); blackout and police already wait.
- `party.fight_wanted(eager := 1.0) -> bool` rolls the dice for a fight (danger + pause after the last one); `fight_ready()`, `fight_mood()`. Never compare danger yourself for that.
- New events: `text` (B: once per message the player SENDS), `key_missing` (B: once per given-up errand).
- Job ids `tidy`, `fridge` exist in JOBS (E registers them). `MIN_OPEN`, `MAX_OPEN`, `EVENT_T` are set.

**Between agents**
- Player (A): `pinned: bool` = cannot walk or jump, may look and click (C uses it). `held`, `take()`, `hold()`, `cig`, `_drop_cig()` stay as they are. `drunk_k()` stays.
- Inventory (A) `jobs.get_node_or_null("inventory")`: `beers: int`, `cigs: int`, `open: bool`, `close()`, `count(kind) -> int` for "beer" / "cig" INCLUDING an unopened one in the hand, `use_up(kind) -> bool` removes one (hand first, then pocket; never a bar-shift drink with meta "shift"). D's friend request uses `count` / `use_up`, falling back to the present code.
- Key prop (B, kitchen.gd): the prop on the fridge stays in the world for good; it is visible only while `jobs.key_at == "fridge"`. Click takes it (`move_key("player")`); while the player has it the same spot reads "Put the kitchen key back" (and works through the fridge's own beer hotspot in front: make the spot easy to hit). Nobody else touches the prop.
- Flatmates (B) `crowd.flatmates`: `list()` now returns all seven, entries `{"name","note","busy","char","state"}` with state "sober" / "tipsy" / "drunk". Drunk ones can be sent too: `fail_chance(who)` / `botches(who)`. `pick_post() -> String`: a random free, not too drunk flatmate without a post, "" if none. `post(who, at, face, cb) -> bool`: like `station()`, but SOFT: `busy()` stays false; `send()` / `station()` on them first emits signal `post_left(who)`, then takes them away. `unpost(who)`.
- Posts (E) `posts_job.gd` keeps one flatmate at the bar and one at the shot table through `pick_post` / `post`; listens to `post_left`. Bar post leaves when `bar_shift` starts (whoever starts it), table post when `jobs.get_node("door_shift_job").running` becomes true or a flatmate takes door_shift over; they come back afterwards.
- Shot shift (C) `door_shift_job.gd`: `running: bool`; `post_spot() -> {"at": Vector3, "face": Vector3}` = where a flatmate stands at the table (world), walkable, also used for its own helper task.
- Fridge (E) `jobs.get_node("fridge_job").empty: bool`: while true A refuses "Take a beer" at hall fridges ("The fridge is empty").
- Empties (E): bottles spawned by the tidy job are in group `tidy_empties`, not `empties`.
- Clicking: **both mouse buttons interact**, right click falls back to drinking when nothing usable is aimed at; E in the world = inventory only. Hold actions test `Input.is_mouse_button_pressed` of either button. Hint texts never say "E" in the world.

## Round 16 contracts
User's words: drunk = more momentum, harder to stop and to turn on the spot; tasks = stylised paper notes at the top like chefs' orders; selection screen revamped; loading = WhatsApp-like group chat of the characters; the scene is preloaded with its characters, then the main character is introduced and starts at the shot shift.
- **Flow:** `menu.tscn` -> (difficulty chosen, `Settings.difficulty` saved) -> `change_scene_to_file("res://scenes/loading.tscn")` -> `scripts/intro/loader.gd` (main session) loads `main.tscn` behind the group chat -> intro shot -> shot shift. The menu has NO loading screen of its own any more.
- **Group chat:** `scripts/intro/group_chat.gd` (`extends Control`, full rect, 320x240, opaque, no dependency on main.tscn): `signal closed`; `func start()`; `func set_progress(k: float)` (0..1); `func set_ready()` (game is loaded: shows "PRESS ANY KEY", any fresh key/click then emits `closed` once; before that, keys only hurry the next message). It must survive frame hitches of 1-3 s (clamp dt). Texts in `data/group_chat.json`.
- **Tickets:** `scripts/jobs/tickets.gd`, created by `hud.gd`, replaces the text list.
- **File ownership:** menu agent: `scripts/menu.gd`, new `scripts/menu/*`. Chat agent: `scripts/intro/group_chat.gd`, `data/group_chat.json`. Ticket agent: `scripts/jobs/hud.gd`, `scripts/jobs/tickets.gd`. Movement agent: `scripts/player.gd`. Main session: `scripts/intro/loader.gd`, `scenes/*`, `party/*`, `jobs/*` otherwise, `crowd/*`. Nobody edits another's file: put it in the report instead.
- **Sound:** never generate music. The user's own recordings are in `sounds/` (`crowd_1..6.ogg`, `balcony.ogg`, see `scripts/sfx.gd` for the effects).
- **Text:** plain readable text, 8 px minimum, nothing overlapping or clipped at 320x240. No pet names, hearts or kisses between characters.
- **Checks:** parse check + at most 3 screenshots; own test scripts go to `/private/tmp/claude-501/s/456228633121/scratchpad`, bounded to about 1 minute, independent runs in parallel (not more than 3 Godot processes each). Stop only processes you started.

## Round 17 contracts
Sounds (recorded by the user, ready in `sounds/`): `Sfx.play_any(node, "hurt")` (you get punched), `"huss"` (panting while sprinting, rare), `"yes"` (sunk a cup, bathroom unclogged, brawl won). Only for the PLAYER's own successes, never for NPCs. Hooked up by the main session: punchout, unclog.
- **File ownership.** Phone agent: `scripts/player.gd`, `scripts/jobs/phone.gd`. Pong agent: `scripts/games/*`, `scripts/minigames/{table_minigame,aim,beer_pong,rage_cage}.gd`, `scripts/jobs/beer_pong_job.gd`. Card agent: `scripts/minigames/door_check.gd`. Receiver agent: `scripts/jobs/receiver_job.gd`, `scripts/props/jobs.gd`. Window/smoking agent: `scripts/window.gd`, window parts of `scripts/house_builder.gd` and `scripts/interior/trim.gd`, `scripts/crowd/{tasks,brain,crowd}.gd`. Main session: `scripts/jobs/jobs.gd`, `scripts/party/*`, `scripts/sfx.gd`, shaders, `project.godot`, `punchout.gd`, `unclog.gd`. Nobody edits another's file: put it in the report.
- **Player:** `player.held != null and player._mode == "two"` = both hands full (receiver, crate). `player.phone(on)` = the arm pose, called by phone.gd.
- **Receiver job:** `jobs.renew(id)` restarts the job's age (no nagging, no LATE stamp) once the music is back on and only the burnt receiver is left.
- **Look:** a full-screen "fried" filter (contrast, colour, sharpening) lies over the 3D world under the HUD: judge colours with it on.
- **Checks:** as in round 16 (own scripts in the scratchpad `/private/tmp/claude-501/s/456228633121/scratchpad/<your area>/`, about 1 minute each, at most 3 Godot processes at a time, at most 3 screenshots; `-- --no-events` stops random events). Other agents edit at the same time: script errors from files that are not yours may be somebody mid-edit; wait a little and retry. Never write to `user://settings.cfg` and don't change `data/*.json` unless told.

## Round 18 contracts
- **Difficulty** (`Settings.difficulty` 0 BABY, 1 NORMAL, 2 PRO; tests: `-- --difficulty=2`): BABY = 2/3 of the jobs; NORMAL as tuned; PRO = as NORMAL, but the player must stay drunk: `party.drunk_needed()` (35 on PRO, else 0) is the level; below it `party.sober_left` counts down from 30 s (-1 = fine), at 0 the WACK ending comes (`party.lost_by == "sober"`). The rule starts after the opening shift, pauses in minigames.
- **Record of the night** (`party`): `stats` (as before), `tally` {event name: times} (names: `EVENTS` in party.gd, e.g. fight_won, fight_lost, blackout, door_good_in / door_good_out / door_bad_in / door_bad_out, unserved, served, scold, gift, refuse, too_late, key_missing, calmed, talk_angry, police_left), `job_log` [{"id", "ok", "who" (flatmate, "" = the player), "t"}], `lost_by` ("fun", "sober", "police").
- **Ending:** the big word (WACK / LAME / BOOOOORING / BUSTED) stays as it is, then the group chat recaps the night, then Play again / Menu.
- **File ownership.** Recap agent: `scripts/party/ending.gd`, `scripts/intro/group_chat.gd`, new `scripts/party/recap.gd`, new `data/recap.json`. HUD agent: `scripts/jobs/hud.gd`, `scripts/menu.gd`. Window agent: `scripts/window.gd`, `scripts/house_builder.gd`, `scripts/interior/trim.gd`, `_send_to_window` in `scripts/crowd/crowd.gd`. Main session: the rest.

## Round 19 contracts
Tests: headless, or `tasks/quiet/godot.sh` for pictures (never a normal window). Shared parts below are written and tested by the main session (`party.gd`, `jobs.gd`, `settings.gd`, `crowd.gd`: read only for everybody else; ask for changes in your report).
- **Practice house** (`Settings.practice`, tests `-- --practice`; never saved, whoever sets it resets it): no guests and no extras, flatmates (hosts), DJs and the table-game players stay. No random jobs, no drift, no nagging, no police / blackout / ending; events still move the meters. Modules that start things by themselves must check it (`talk_job` approaches, BABY helpers, neighbours).
- **Coolness** (`party.cool`, hidden, never shown or named to the player as a number): +9 per puff inside, fades 0.12/s. `party.is_cool()` (from 40): only guests with aggressive 5 pick fights; `party.fight_wanted(eager, aggressive)` checks that, so pass the meter. Fun lost by talk_wrong / refuse / too_late shrinks by itself. `party.patience()` 1..1.75: multiply every deadline you own with it (`GRACE` already does).
- **Take over from a flatmate:** `jobs.helper_takeover(task_id) -> bool` frees the claim and calls the module's `helper_takeover(id)`: the player now holds what the flatmate carried and the job goes on from that step. The flatmate's side (hotspot on them, errand ended without failure) is flatmates.gd.
- **Esc menu:** `scripts/pause_menu.gd` (Esc agent): pauses the tree, "Continue" / "Give up", then "Are you sure?". `minigame.gd` gets `ask_give_up()` (opens it) and `give_up()` (overridable, default `end(false)`); a minigame that handles Esc itself calls `ask_give_up()` there instead. In the world Esc opens the same menu: give up = back to the main menu; if a node of group "tutorial" exists, its `on_give_up()` is called instead. Giving up beer pong / rage cage counts as lost.
- **Modules** may offer `guide_targets(id) -> Array` (Node3D or Hotspot the player has to use next) for the tutorial's guide; without it the guide takes the enabled hotspots near `jobs.active[id].where`.
- `jobs.MODULES` already lists `neighbours_job` and `guide` (skipped while the files are missing). Job "calm" is now titled "Neighbours at the door".
- **File ownership**
  - Tutorial agent: new `scripts/tutorial/*`, `scenes/tutorial.tscn`, `data/tutorial.json`, `scripts/jobs/guide.gd`; `scripts/menu.gd`, `scripts/menu/*`, `scripts/jobs/{phone,tidy_job,unclog_job,puke_job,couple_job,beer_pong_job,rage_cage_job,shots_job,bar_shift_job,hud,tickets}.gd`.
  - Flatmate agent: `scripts/crowd/{flatmates,tasks}.gd`, `scripts/jobs/{receiver_job,restock_job,fridge_job,posts_job}.gd`, `data/messages.json`.
  - Door agent: `scripts/jobs/{door_shift_job,calm_job,neighbours_job (new)}.gd`, `scripts/minigames/door_check.gd`, `data/profiles.json`, `scripts/intro/loader.gd`.
  - Talk and brawl agent: `scripts/jobs/talk_job.gd`, `scripts/minigames/{talk,punchout}.gd`, `data/talk.json`, `scripts/crowd/brain.gd`, `scripts/character/character.gd`.
  - Esc agent: new `scripts/pause_menu.gd`, `scripts/minigames/{minigame,table_minigame,unclog,pour}.gd`, `scripts/player.gd`.

## Round 23: breakdown, meters, run-through tutorial
- **Breakdown** (`party.meltdown: bool`, signal `party.broke_down(on)`): stress that reaches 100 stays there, no sprint. Ends with `party.calm_down()` (stress 0): after crying in the shower (`scripts/jobs/cry_job.gd`, module "cry_job") or by itself when a sip takes `drunk` to `party.DROWN` (75). Never in practice mode.
- **Receivers** (`dj_overheat`, `room5_overheat`): only the player, `helper_tasks()` is empty; the ticket is stamped ONLY YOU.
- **Bottles**: never within `scripts/games/zone.gd` `blocks()` of beer pong / rage cage.
- **Talks** (`talk_job.force(kind)`, also used by the tutorial): "acquaintance" = always the questions, "acquaintance_game" = always a challenge, "drunk" = always the challenge, "ramble" = the drunk's pointless question, "friend", "aggressive" as before.
- **The phone's banner** (`phone.gd _toast`) places itself, hud.gd no longer moves it.
- **File ownership**: meters agent `scripts/jobs/hud.gd` + new `scripts/jobs/meters.gd`; tutorial agent `scripts/tutorial/*`, `data/tutorial.json`, `scripts/jobs/phone.gd` (all but the hand), `scripts/jobs/guide.gd`; talk agent `scripts/jobs/talk_job.gd`, `scripts/minigames/talk.gd`, `data/talk.json`; hand agent the phone hand in `scripts/player.gd` (PH_*, phone_*) and `_build_hand` / `_follow_hand` in phone.gd; shower agent new `scripts/jobs/cry_job.gd` and `scripts/sfx.gd`.

## Round 24 contracts (plan: ~/.claude/plans/ok-heres-what-i-warm-lynx-of-7343f28b-f362-43f0-b139-5116b24b16fe.md)
Five agents (A-E, sections of the plan) in parallel on one tree. **Edit only your own files** (named in your plan section). A parse error elsewhere is work in progress: wait and retry, never fix it. Nothing goes online. Scratch: `/private/tmp/claude-501/s/096670374514/scratchpad/<letter>/`; the state before this round is in `.../scratchpad/backup_r24/`.
Tests: `--headless`, or `tasks/quiet/godot.sh [seconds] --path . ...` for pictures. Never a normal window, never take focus, keyboard or mouse. Bound every run; stop only processes you started. Tests that save settings: put the user's `settings.cfg` back afterwards (copy in backup_r24/). The leak messages at exit ("resources still in use", "RID allocations", "ObjectDB") are normal.
- **Keys** (`scripts/settings.gd`, done, read it): `Settings.down("forward")` held, `Settings.hit(event, "bag")` fresh press, `Settings.code(a)`, `key_name(a)`, `fill("Press {phone}")`, `rebind(a, code) -> bool` (swaps), `reset_keys()`, `action_of(code)`, signal `keys_changed`, `KEYS` {action: [default, label]}, `FIXED`. Actions: forward back left right run jump phone bag sip smoke drop note. Esc, Enter, Backspace, arrows, F3, F6 and the mouse are fixed. No KEY_W & co. outside settings.gd.
- **Avatar** (`templates.gd`, done): `Templates.avatar()` = the player's look for this round, `new_avatar()` draws one (only player.gd `_ready` calls it), `Templates.guest(rng, female)`.
- **Stress** is hidden (party.gd `BREAKDOWN := false`): no text, note or meter may show it. `focus()` / `lag()` stay in use.
- **HUD**: `hud.point_out(meter)` with "drunk" / "danger" / "fun" comes from E after the user has picked a design; callers guard with `has_method`.
- **Phone**: Up/Down choose, Enter confirms, Left/Right scroll, Backspace/Esc back.
- Done by the main session: settings.gd, templates.gd, party.gd, talk_job.gd (names by gender), loader.gd, outside_fog.gd, main.tscn.

## Round 27 contracts
Agents in parallel on one tree. **Edit only your own files.** A parse error elsewhere is work in progress: wait and retry. Nothing goes online. Scratch: `/private/tmp/claude-501/s/096670374514/scratchpad/r27/<letter>/`; the state before this round: `.../scratchpad/backup_r27/`. Tests as in round 24 (headless or `tasks/quiet/godot.sh`, never a window, focus, keyboard, mouse or audible sound; bounded; at most 3 Godot processes; settings.cfg unchanged). A test that must not be disturbed by other agents' edits: run it on a copy of the project.
- **Aura** (was coolness): `party.aura` 0..100 hidden, `aura_k()` 0..1, `has_aura()` (from 40), signal `aura_up(amount)`, `gain_aura(n)`. It comes through `party.event()`: see `AURA` (combo, close_call, game_won, fight_won, bar_good, puff inside). In texts it is called "aura", always as something good.
- **Stress**: hidden, `party.strain()` 0..1. `party.answer_time(secs)` = time to answer (x1.15 calm .. x0.7 at full stress); talk.gd uses it already.
- **Questions**: `jobs.play("talk", ctx)` with `rounds` (see talk.gd's header).
- **Drinks at the bar**: events `served`, `bar_good`, `bar_bad`.
- Done by the main session (read only): party.gd, police.gd, talk.gd, talk_job.gd, pong_game.gd, brain.gd.
- **Owners:** T `scripts/tutorial/*`, `data/tutorial.json`, `scripts/jobs/{phone,chore_app,guide}.gd`. L `scripts/jobs/{organs,head_fx}.gd`, new `liver_funk.gd`. B `scripts/jobs/bar_shift_job.gd`, new `scripts/jobs/thought_bubble.gd`, `data/bar_talk.json`. K new `scripts/jobs/item_get.gd`, `scripts/props/kitchen.gd`. A new `scripts/party/aura_fx.gd`, `scripts/player.gd`.

## Round 28 contracts
Thirteen agents work on one tree at the same time. **Edit only your own files**; a parse error elsewhere is work in progress (wait, retry). You were given at most two tasks: do those well, nothing else. Be quick: the user is waiting.
- **Tests, short:** parse check; ONE headless test of your own logic, about a minute at most (high time_scale); at most 2 pictures through `tasks/quiet/godot.sh`. Never a normal window, never the user's focus, keyboard, mouse or audible sound. At most 1 Godot process per agent. No playthroughs, no bots: the user tests the game. `settings.cfg` stays as it is. PIL is broken, use ffmpeg. Nothing goes online. Do not spawn agents.
- Scratch: `/private/tmp/claude-501/s/096670374514/scratchpad/r28/<number>/`; state before the round: `.../scratchpad/backup_r28/`. Final report: at most 8 lines (done / not done / files / open doubts).
- **Aura** (party.gd): -100..100, drifts to 0. `gain_aura(n)` -> signal `aura_up(n)`, `lose_aura(n)` -> `aura_down(n)`; `aura_k()` 0..1 (positive part), `deficit()` 0..1 (negative part), tables `AURA`, `AURA_LOSS` by event name.
- **Events** new: `stacked`, `combo_hard`, `kid_in` (let in at the shot table), `kid_out` (turned away there), `kid_home` (sent home later).
- **Kids:** `Templates.kid(rng) -> Dictionary` (agent 12; contains `"kid": true`; until it exists `Templates.guest(rng, rng.randf() < 0.5)` merged with `{"kid": true, "height": 0.72}`). `crowd.add_guest(template, meters)` then sets meta `kid`: their life is only "wander", `brain.available()` is false, no talks, no shoving. `party.kids` = children inside; ONLY kids_job.gd changes it. **Rule without exception: children are never shown with alcohol, cigarettes or a shot, never drunk, lying around, in the couple job, flirting, hit or insulted for being children; ordinary children's clothes, about 11 to 14 years old.** The joke is always on their bad disguise and on the grown-ups.
- **Drunk guests:** `brain.drunk` 0..100 (agent 13). Poses by agent 2 in character.gd, always called through `has_method`:
  `set_drunk(k: float)` 0..1 staggering walk and sway while standing (blends over any walk/idle); `lie_down()` sinks to the floor and stays; `sit_up()` / `get_on_feet()` back up; `lean_on(target: Node3D)` walks with the arm over that person's shoulder (null = stop; the owner moves the body, the pose follows its speed); `sit_wall()` slides down with the back to a wall / railing and stays. All report `busy()` sensibly.
- **Player:** `player.lean_on(node)` = slower, no sprint, the walk sways; null ends it. `player.leaning`. WASD walks while the phone is open (the phone must not swallow those keys), no sprint.
- **Phone** (agent 4): `phone.show_list()` opens the chat list, `phone.on_list() -> bool`; `phone.show_chat(who)`; signal `chat_opened(who)` when the user picks a chat in the list. Back from a chat leads to the list.
- **Sounds:** groups `combo`, `shit_talk`, `moan`, `yes` in sounds/ (agent 14), played already by table_game.gd `voice(group)`.
- **Highlight:** player.gd adds `scripts/highlight.gd` (Node, `setup(player)`) if the file exists.
- **Owners:** 1 `scripts/jobs/{item_get,thought_bubble,bar_shift_job}.gd`, `scripts/sfx.gd`, `scripts/minigames/talk.gd`, `scripts/intro/loader.gd`, new `sounds/gen/`. 2 `scripts/character/character.gd`. 3 `scripts/tutorial/coach.gd`, `data/tutorial.json`. 4 `scripts/jobs/{phone,chore_app}.gd`. 5 `scripts/party/aura_fx.gd`. 6 new `scripts/party/aura_pop.gd`. 7 new `scripts/games/fire_edge.gd`, `scripts/minigames/table_minigame.gd`. 8 `scripts/games/{pong_game,ball}.gd`, `scripts/player.gd`. 9 `scripts/jobs/{organs,head_fx}.gd`. 10 new `scripts/highlight.gd`, `scripts/jobs/hotspot.gd`. 11 `scripts/jobs/door_shift_job.gd`, `scripts/minigames/door_check.gd`, `data/profiles.json`. 12 `scripts/character/templates.gd`, new `scripts/jobs/kids_job.gd`. 13 `scripts/crowd/{brain,tasks,crowd}.gd`, new `scripts/jobs/fresh_air_job.gd`, `data/messages.json`. Main: party.gd, jobs.gd, police.gd, table_game.gd, cage_game.gd, talk_job.gd.

## Round 29 contracts
Five agents on one tree. **Edit only your own files**; tests and reports as in round 28 (short, silent, no focus, at most 1 Godot process each; report at most 8 lines). The user has the game open: never stop that process. Scratch `/private/tmp/claude-501/s/096670374514/scratchpad/r29/<number>/`, state before the round `.../scratchpad/backup_r29/`.
- Done by main: party.gd (every open job drains fun or raises danger from the start, `TASKS`, `heat(id)` 0..1), tickets.gd (colour from heat, no LATE stamp), `fight_won` 25 aura, door_shift as frequent as the other jobs.
- **Screen edge designs** (agents 1, 2): each a script `scripts/games/edges/<name>.gd`, `extends ColorRect` (or Control), same interface as `scripts/games/fire_edge.gd` (`set_streak(n)`, `off()`, sizes itself, mouse ignored, dark when its parent is disabled), from 2 in a row, growing to 6+, flare on every hit, collapse on a miss. The game keeps the old one until the user has picked.
- **Owners:** 1, 2 their files in `scripts/games/edges/`. 3 `scripts/player.gd` (two-handed carry only). 4 `scripts/jobs/{door_shift_job,kids_job}.gd`, `scripts/tutorial/coach.gd`, `data/tutorial.json`. 5 `scripts/jobs/thought_bubble.gd`, the towel rail (props/bathroom.gd or its place in the layout).

## Co-op contracts (2-4 players, plan: ~/.claude/plans/ok-here-is-whats-precious-book-of-d767588f-8de0-49bd-ae3a-32c3a9d9166f.md)
Read this section, the plan's table "What the user decided" and `docs/assets.md`; skip the older rounds unless you need them. **Edit only your own files.** A parse error
elsewhere is work in progress: wait a minute and retry, never fix it. No git: copy your files to your scratch folder before changing them. A backup of everything: `~/Desktop/projects/game_backup_coop` (read only).
**Solo must play exactly as before.** Tests never take focus, keyboard, mouse or sound: `--headless`, pictures only through `tasks/quiet/godot.sh` (it refuses, exit 75, while the
user's own game is open: then do everything else first and retry later; never close that game). At most ONE Godot process per agent at a time. Stop only processes you started, by pid.
Explicit types when the right side is a Variant; `preload` instead of class names. Report: at most 10 lines (done / not done / files changed / unverified).

**Character, co-op part** (owner: Animations; new code in `character/character.gd` section "co-op" and `character/duo.gd`)
- One-shots and poses, all driven by the rig itself, usable by guests, flatmates and players' bodies:
  `drag_pose(on: bool)` + `drag_hands(l: Vector3, r: Vector3)` (bent over, both hands on somebody's wrists at these world points; the legs walk backwards by themselves when the body moves backwards),
  `black_out()` / `wake_up()`, `give_to(target: Node3D)` (signal `gave` when the hands meet), `pour(secs: float)`, `texting(on: bool)`,
  `dance_ready(on: bool)`, `dance_step(dir: String, good := true)` ("up" / "down" / "left" / "right", lands exactly on the beat 0.25 s after the call), `dance_miss()`, `dance_finish()`.
- `duo.gd`: `static func beat_up(world: Node3D, foe: Node3D, mates: Array, at: Vector3, dir: Vector3) -> Node` (2-4 mates against 1, about 5 s, signal `finished`, property `cam` = Transform3D of a good camera now);
  `static func brawl(world: Node3D, a: Node3D, b: Node3D, at: Vector3) -> Node` with `hold(i: int, who: Node3D)`, `release(i: int)`, `calm()`, signal `finished`.
- Mirror support, so that a copy of a Character on another computer looks the same: `var puppet := false` (no physics, no own collisions; `net_to(pos: Vector3, yaw: float, vel: Vector3)` each update,
  smoothed by the rig), `signal acted(action: String, data: Array)` whenever an action really starts, `net_act(action, data)` plays it on a puppet at once, `net_state() -> Array` / `net_apply(a: Array)` = everything that lasts
  (held items by kind, cigarette, talking, dance level, cheer, drunk, box stance, block, stunned, cuffed, ghost, lying / sitting, carry, texting, drag pose). Only plain values in them, no Objects.

**Dance duet** (owner: Dance): `minigames/dance.gd` (timing and judging, shared) + `dance_a.gd` / `dance_b.gd` / `dance_c.gd` (looks). 120 BPM = `party_room.gd` BPS, at most 20 s, 4 direction keys (Settings actions forward / back / left / right),
both get the same move on the same beat. ctx `{"design": "a"/"b"/"c", "seed": int, "me": Character, "mate": Character, "start_ms": int}`; signals `my_hit(beat: int, quality: float)` (0 = miss); `mate_hit(beat, quality)` is called from outside. Without a mate (test menu) a pretend one hits 85 %.

**Network layer** (owner: main session; read the headers of `scripts/net/net.gd`, `mirror.gd`, `friend.gd`). Autoload `Net`. Solo: `Net.running == false`, nothing of it is active.
- The host runs all rules; `Net.client()` = this computer only shows the night. `Net.who()` = the player being served (the clicker / whoever finished a game, else the local one). After an `await` the context is
  gone: keep `var who := Net.who()` and pass it on (`party.event(x, who)`, `party.take_stage(n, who)`, `jobs.play(id, ctx, who)`, `Net.flash(who, text, secs)`). `Net.players()` = all bodies, `Net.count()`, `Net.name_of(p)`.
- `party.drunk/stress/aura/stage/easy`, `jobs.busy/locked/current` are those of `Net.who()`. `party.free_players()`, `party.slow_time(why, k)`, `party.time_k`, `party.seize(stage)`.
- Friends' bodies (`friend.gd`) stand in group "player" after the local one and answer like `player.gd`; `teleport(at, yaw)` instead of writing `global_position`.
- Two computers headless: `<godot> --headless --path . -- --host=2 --net-log=30` and `... -- --join=127.0.0.1 --net-log=30` (ports: add `--port=N`, your own number, to both). They stop by themselves.

**Lobby** (owner: Lobby): `Net.host(name, look)`, `Net.join(address, name, look)`, `Net.change_look(n)`, `Net.start_night(level)`, `Net.leave()`, `Net.roster`, signals `roster_changed`, `failed(why)`, `night_starting` (everybody: go to the loading screen),
`loaded()` once this computer is ready, `begun` when all are. Looks: `scripts/net/looks.gd` (`COUNT`, `look(i)`).
- Tests: `tasks/coop/two.sh <port> <secs> [client script] [host args]` (host + client, about 25 s) and `tasks/coop/solo.sh` (solo against the backup: must print SOLO SAME).
- **Scratch folder of the co-op round: `$TMPDIR/coop/<yourname>/`** (create it). The older `/private/tmp/claude-501/...` paths are closed: do not use them any more.

### Phase 2: gameplay (rules for every agent)
- User's picks (2026-12-24): dance **A and C, drawn at random each time** (B is out). Guests, flatmates and friends hold beers the same way.
- **Godot runs: every single one through `tasks/coop/slot.sh`** (at most 3 at once on this 8 GB Mac, it waits for a free place): `tasks/coop/slot.sh perl -e 'alarm 90; exec @ARGV' <godot> --headless ...`,
  two-game tests `tasks/coop/slot.sh -2 tasks/coop/two.sh <your port> <secs> ...`. Tests about a minute, no long playthroughs. The user tests the game themselves.
- The folder is a git repository now (`git diff`, `git show HEAD:<file>` to compare). Only the main session commits and pushes: no commit, push, stash, checkout, reset or clean.
- Shared files belong to the main session: `jobs/jobs.gd`, `party/party.gd`, `net/*`, `player.gd`. Need something there? Work around it with a guard or name the exact lines in your report.
- Already registered: jobs `duo_bar`, `brawl`, `dance` (`jobs.gd` JOBS / MODULES / DUO, costs in `party.gd` TASKS, short titles in `tickets.gd`). Modules: `scripts/jobs/{duo_bar,brawl,dance}_job.gd`, `can_start()` only with `Net.count() >= 2`.
- Module code runs on the host for all players. The one who clicked is `Net.who()`: keep it (`var who := Net.who()`) before any `await`. What a client must see and the mirror does not catch by itself
  (header of `net/mirror.gd`) you report with `add` / `thing` + `push`. List in your report what a friend sees and what not.
- After your change: parse check without new warnings, `tasks/coop/slot.sh -2 tasks/coop/solo.sh` prints SOLO SAME, one `two.sh` run of your feature.

## Local co-op contracts (one screen, phones as controllers; plan: ~/.claude/plans/prancy-squishing-jellyfish-of-c6581a66-c34f-4a10-b1da-4a78c77b72ea.md)
- **Shell** (the visible window, `scripts/local/shell.gd`) shows the pictures of the **panes** (hidden copies of the game, one per player, `scripts/local/pane.gd`, joined through Net on 127.0.0.1). The phones talk only to the shell (`pad_server.gd`): page over HTTP port 8642, WebSocket port 8643 at the same address.
- **Phone -> shell**, one JSON object per message:
  - `{"t":"hi","token":"<from localStorage or empty>","name":"Nico","look":3}` first, also after a reconnect
  - `{"t":"b","id":"use","on":1}` button down / `"on":0` up. ids: use drink smoke phone pockets drop jump pause up down left right ok back a1 a2 a3 a4 punch_l punch_r dodge_l dodge_r block forward throw hold swipe_l swipe_r
  - `{"t":"s","x":0.0,"y":-1.0}` stick, -1..1, y up = -1, length >= 0.95 = run; `0,0` on release; at most 30 per second
  - `{"t":"l","x":4.5,"y":-1.0}` look / aim: finger movement in CSS px since the last one, at most 60 per second
  - `{"t":"v","x":0.0..1.0}` slider (volume)
  - `{"t":"ping","n":12}` -> `{"t":"pong","n":12}`
- **Shell -> phone**: `{"t":"you","n":1,"color":"#e8b23a","token":"..."}`, `{"t":"layout","id":"house"}` with id: lobby house list talk (`"n"`: number of answers) fight dance aim door hold volume watch, `{"t":"buzz","ms":40}`.
- The phone lets go of everything on touchcancel, blur, hidden page, lost connection and change of layout.
- Plain http in the local network: no motion sensors, no wake lock API, no internet, no external fonts or scripts. iPhone Safari (no full screen API, no vibration, safe areas, edge swipes, double-tap zoom) and Android Chrome. Landscape.
- **Step 3 (build), decided 2026-12-25:** the controller is design B "plain": `data/pad/index.html` (A and C in docs/designs/pad_unused). Progress and findings: `tasks/context_local_coop.md`.
- **pane.gd -> shell**, 10 x a second: `{"t":"state","layout","shared","fun","danger","time","steps"}`, optional `"n"` (talk: number of answers). `shared` = one big picture (player 1's), buttons then go to all panes.
- `Settings.pane` (this copy is played with a phone), `Settings.pane_n`, `Settings.pad("normal text", "text for the phone")`, `Settings.key_name()` / `fill()` already give the phone's button names, `Settings.own_sound_only()` = this copy must not play what the whole house hears. Always `Settings.mouse_mode`, never `Input.mouse_mode`.
- With `Settings.pane == false` nothing may change: solo and online co-op stay exactly as they are (check: `tasks/coop/slot.sh -2 tasks/coop/solo.sh` says SOLO SAME).
- Testing: `tasks/coop/slot.sh -2 tasks/local/two.sh <seconds> [picture.png]` = shell, 2 hidden panes, 2 pretend phones (`tasks/local/phones.gd`; copy it to $TMPDIR for your own scripted presses, `P=<path>` in front of two.sh uses that one). It uses fixed ports: only one at a time, so ALWAYS through slot.sh -2 (waits for its turn). Never put DYLD_ variables in front of perl. Keep every run under a minute. Parse check after every edit.

## Round "gestures + quick lobby + WG board" (2026-12-25). Plan: ~/.claude/plans/prancy-squishing-jellyfish-of-c6581a66-c34f-4a10-b1da-4a78c77b72ea.md (approved: sections 1-3 are the spec)
**Rules for everybody**
- Only the files you own (table in the plan). Need a line elsewhere? Name file, line and text in your report. No commit, push, stash, checkout, reset, clean. No deleting of files you did not create.
- Never take the user's focus, keyboard, mouse or sound. Godot only through `tasks/coop/slot.sh` (it waits for a place; two-game tests `slot.sh -2`), `--headless` or `tasks/quiet/godot.sh`; that one refuses (75) while the user's game is open: then stay headless. Tests about a minute, no playthroughs. Scratch: `$TMPDIR/quick/<yourname>/`.
- Read `docs/assets.md` first, reuse what is there. GDScript: explicit types for Variants, `preload`. Solo, tutorial and online co-op stay exactly the same: every new behaviour behind `Settings.quick` (or `Settings.pane`).
- Showing (user, 2026-12-25): design variants are NOT opened one by one. The main session puts all on one page and opens that once. Texts on them short, plain, no made-up features. Then report. Report at most 10 lines: done / not done / files.

**Phone messages, new.** Same transport as before (`b` = {"t":"b","id","on"}, a tap = on 1, about 70 ms later on 0; `s` stick, `l` finger movement).
- layout `house`: `s`; `l`; `use` (tap); `still` on/off (finger resting on the right half >= 250 ms without moving, off when lifted or when it starts to move); `phone` (swipe up, upper right); `pocket` (swipe down, upper right); `pause`. Gone: drink, smoke, drop, pockets, jump.
- layout `list` (phone, pockets, pause menu): `up` / `down` on touching, held: repeated on/off pairs after 350 ms every 130 ms, after 1.2 s every 70 ms; (the left half has only the arrows, no swipes); `ok` (tap right half); `away` (swipe down, upper right); `left` / `right` (sideways swipe, right half; in phone and pockets the game takes `left` as BACK, in the pause menu they change values); `l` (drag up / down that starts in the lower right).
- layout `fight`: `punch_l` `punch_r` (tap on that half), `head_l` `head_r` (swipe up on that half), `dodge_l` `dodge_r` (swipe sideways, either half), `block` on while the finger that swiped down stays, `star` (both halves tapped within 80 ms, neither moved), `pause`.
- layout `board`: `page_l` (previous) / `page_r` (next; finger moves left), `close` (swipe down). Whole screen, any place.
- `lobby` message of phone 1: `level` 3 = quick lobby.
**In the game**
- `Settings.quick` true in every copy during the quick lobby, `Settings.practice` then, too. `scripts/local/quick.gd` hangs under main (node "Quick", group "quick"), `quick_list.gd` below it (host only).
- Host runs all rules; the one who acted is `Net.who()`. Swipe down behind the bar calls (host, as that player) `leave_bar()` of `bar_shift_job.gd` (Sonnet 5 writes it; returns true if they were behind the bar; it finds out whether the solo or duo shift is meant).
- `quick_list.gd` may call `jobs.start(id)`; the modules keep working normally with an active job in the quick lobby. "Everybody home" calls `leave_all()` of `bar_shift_job.gd` if there.

## Local co-op, up to four (2026-12-25)
- `PadServer.places` 4 in the lobby; `seat(who)` renumbers to 1..n at the start and sets `locked` (token or name gets back in, else "full"). `here()`, `boss()`, `next_free()`.
- The "lobby" message has `boss` (who picks and starts). `shell.PLACES` = 4, `shell.places` = players of the running night; panes get `--crew=N`.
- Tests: `N=4 tasks/coop/slot.sh -2 tasks/local/two.sh <s> [pic]`; 4 copies only with the machine to yourself.

## Hold to drink and smoke (2026-12-26)
- **pane.gd -> shell**, `state`: `"hold":1` while a resting finger would drink / smoke (`tap_consumes()`, not on a "(hold click)" thing). **Shell -> phone**: `{"t":"layout","id":"house","hold":1}`.
- Phone, layout `house`: a `still` pressed with `hold` stays on until the finger is lifted; the finger may look about meanwhile. Without `hold` it goes off on moving, as before. `smoke` (aim layout) is press / release.
- `player.gd`: a held C / V / mouse button keeps the sip / puff going (`_holding`, checked against `Input` every frame; `frozen` clears it). The party event counts at each swallow / drag.
- `Character.burn(item, left 0..1)` shortens a cigarette. `friend.gd describe()`: [1] swallows left (0 = no cigarette), [5] held at the mouth. `Net.VERSION` coop-2.
- Your own cigarette is held near the mouth end (`player.gd CIG_GRIP`) and burns further down (`CIG_STUB`) than the outside one. `net_state()[2]` = lit state + 10 * drags finished.

## Rooms out of sight are not drawn (2026-12-26, `scripts/room_sight.gd`)
- Nothing is baked: right before each picture the node "RoomSight" (child of House) works out from `L.LEVELS` (rooms, walls, openings, stairs) and the garage which rooms can be seen from the camera, doors and windows always open, and gives that camera only those rooms' visual layers. `visible` is never touched. A new room, wall or opening in `layout.json` needs nothing; if the plan makes no sense (rooms overlap, the stairs have no outer wall) it warns and draws everything.
- Furniture from `furniture.json` and doors get their rooms' layers when the house is built (`adopt()`), if they stand wholly in rooms; what touches the stairs, the balconies or the outside stays on layer 1 = always drawn. Everything made later (bottles, cups, crates, games' sets) is on layer 1 too: nothing to do. A piece that is moved, taken out or duplicated goes back to layer 1 by itself.
- A piece of furniture with a part that swings out more than its own box (like the fridge's door): give `adopt()` the space it needs, as `_ready()` does for "FridgeDoor". A single part that wanders off into another room must be put on `layers = 1` before it goes.
- People: only their body (shader `psx_char`) follows their hips from room to room; what they hold is always drawn.
- Layers 2-17 are taken (18-20: hand with the phone). A tool that needs layers calls `load("res://scripts/room_sight.gd").stop(get_tree())` first (it switches itself off under tools/clip.gd). Other cameras with the default `cull_mask` see everything. A new hole between rooms that is not in the layout (hatch, broken wall) must become a portal in `_plan()`.
- Tests without it: `load("res://scripts/room_sight.gd").off = true` before the house is built.

## Round "three acts" (2026-12-26). Plan: ~/.claude/plans/i-wanted-to-extend-quiet-knuth-of-e8652f16-932a-4d0d-a9da-6d0dfc6514bc.md (approved, it is the spec)
**How it hangs together** (owner: main session). Every act loads the house fresh (`scenes/loading.tscn`, `intro/loader.gd`). `Settings.act`: 0 = just the party (the game as it was), 1 = before, 2 = party, 3 = after. What goes from one act to the next lies in `Settings.night` (Dictionary). Acts 1 and 3 run with `Settings.practice = true` (empty house, meters stand still, no random tasks), so act 2 stays the game as it was. With `Settings.act == 0` nothing may change: `tasks/coop/solo.sh` says SOLO SAME.
**Rules for everybody**
- Only the files you own. Need a line elsewhere? Name file, line and text in your report. No commit, push, stash, checkout, reset, clean. No deleting of files you did not create.
- Never take the user's focus, keyboard, mouse or sound. Every Godot run through `tasks/coop/slot.sh` (waits for a free place): `--headless`, or `tasks/quiet/godot.sh` for pictures (refuses with 75 while the user's game is open: then stay headless). No playthroughs, every run under a minute. Scratch: `$TMPDIR/acts/<yourname>/`.
- Read `docs/assets.md` first and `tasks/lessons.md` for geometry. GDScript: explicit types for Variants, `preload`. PS1 look: low poly, chunky, small textures, shared materials from `prop.gd`.
- Versions are shown together on ONE page by the main session. Do not open anything. Report at most 10 lines: done / not done / files.
**Picture tool:** `tasks/coop/slot.sh tasks/quiet/godot.sh 60 --path . --fixed-fps 30 -s res://scripts/tools/acts_sheet.gd -- --name=<x> <type or a+b@x,y,z,yaw> ...` (header of the file; prints size and triangles; `--turn` for 24 views all round). Final pictures go to `previews/acts/`.
**Daylight:** `scripts/acts/daylight.gd` `apply(main, "night" | "dusk" | "morning")`, `mix(main, a, b, k)`.

### Wave 1: versions
- **Living room furniture** (`scripts/props/living.gd`, category "living", own ITEMS): for v in 1..3 `sofa_a<v>` (long part of the L, about 2.2 x 0.85 x 0.95), `sofa_b<v>` (short part, about 0.95 x 0.85 x 1.45; stands flush at one end of the long part and makes the L), `living_table<v>` (about 1.8 x 0.75 x 0.85), `living_chair<v>`, `tv_board<v>` (TV on a lowboard, ONE piece, about 1.5 x 1.2 x 0.45). Every piece has to go through a 1.25 m wide door lengthwise: depth at most 0.95. Front +z.
- **Statues** (`scripts/props/statues_a.gd`: `guanyin`, `saint`, `blacklung`, `combostar`; `scripts/props/statues_b.gd`: `pacifist`, `dirtydancing`, `ironliver`, `diplomat`), types `statue_<name>_<1..3>`, about 0.24 wide, 0.4 high, 0.2 deep, on a small plinth with an empty name plate (no letters), `"solid": false`, at most 1500 triangles. They stand on a shelf and are held up big (item_get.gd): must read as what they are from 1.5 m at 320x240. The three versions differ in pose / idea / material, not only in colour.
- **The landlord** (`scripts/acts/marc_looks.gd`, `const LOOKS := [...]`, three complete looks in the format of `templates.gd`): a landlord in his fifties; three different types of person, none of them close to a guest, a flatmate or a police officer.
- **Films** (`scripts/acts/films/open_a.gd`, `open_b.gd`, `morning_a.gd`, `morning_b.gd`). `extends Node`, `signal finished`, `func play(main: Node3D, cam: Camera3D, say: Callable, fade: Callable) -> void`, `func skip() -> void`, `func clean_up() -> void` (everything it made or moved is gone / back). `say.call(big: String, small: String)` = the captions of the loader's intro ("" = none), `fade.call(alpha: float, secs: float)` = black. 12-18 s each, daylight changes through daylight.gd. The film knows nothing of loader, menu or player; the house is loaded, no guests in it, the flatmates may be there (hide and restore them). Clips for the page: `previews/acts/open_a.mp4` ... 

### Wave 2: the game (starts after the user's pick)
**What is there** (main session; read the headers): `scripts/acts/acts.gd` (conductor: times and all numbers to tune at the top, `prepare / start_values / collect / next`, node "Acts" with `left`, `running`, `haul`, `part`, signals `changed`, `over`, `end()`), `haul.gd` (furniture: `pieces`, `fill(key)`, `stored(key)`, `is_store`, `locked / set_locked`, `carrying`, `helper`, signals), `pair_carry.gd`, `daylight.gd`. Tests: `tasks/acts/carry.sh` (0 wrong), `tasks/acts/flow.sh "0 1 3"` (starts acts through the loader without chat and film; `SECS=20` for longer acts). A flatmate the part uses goes into `acts._busy` so that `haul` does not take them for carrying.
**`part` interface** (before.gd / after.gd): `setup(acts)`, `todo() -> [{"id", "text", "n", "of"}]` (short English texts), `done() -> 0..1`, `finish()` (awaited by acts.gd when time is up or `acts.end()` was called); emit `acts.changed` whenever todo() changes.
- **F, act 1** (`scripts/acts/before.gd`, `scripts/acts/dj_setup.gd`): tasks furniture (weight .4), game tables (.2), bar stock beer / long (.2; the garage shelves and the counter of `bar_shift_job.gd` / `restock_job.gd` as the quick lobby uses them), lock every lockable room (.2). The two DJs bring and build their gear themselves over the first two minutes (the placed furniture of types dj_*, led_wall, truss_gate, dance_floor starts hidden and without collision and appears piece by piece with them at work; all back in place at the end whatever happens). Everything done: "Ready" can be clicked at the front door or on the phone: `acts.end()`. `finish()` calls `acts.to_party(done(), {"beer": bool, "long": bool})`.
- **G, act 3** (`scripts/acts/after.gd`, `scripts/acts/mess.gd`): the mess from `Settings.night` (`empties`, `open`, `party.tally`): 12-30 bottles in party rooms and hallways, 1-3 puddles, 2-4 trash bags, smoke (windows to open). Tasks with weights: furniture to its goals .35, game tables .1, bottles .2, puddles .15, trash .1, windows .1. Two flatmates clean by themselves and by phone order; reuse tidy_job / puke_job / window.gd parts. Every bit done takes its share off `party.danger` and `party.stress` (down to `acts.LEFT` of what the night left). `left_over() -> {"bottles": n, "pieces": n, "puke": bool, "smoke": bool, "trash": bool, "spots": [{"kind", "at": Vector3, "text"}]}` for Marc. `finish()` awaits `scripts/acts/marc.gd` `inspect(acts, left_over)`, then `scripts/acts/score_screen.gd` `show(acts, evicted)`.
- **H, Marc** (`scripts/acts/marc.gd`): `inspect(acts, found) -> bool` (awaitable, true = evicted): he rings, comes in, 4-7 quick shots of what he REALLY finds (spots), one line each (`data/acts.json` "marc"), danger rises visibly per find (bottle +1, at most 20; piece +6; puke +10; smoke +5; trash +5); nothing found: he is satisfied and a little disappointed. Danger 100: EVICTED (splash in the way of `party/splash/`). At most 30 s, skippable (numbers stay the same).
- **I, menu, act HUD, score screen** (`scripts/menu.gd` page "acts" after BABY / NORMAL, `scripts/acts/act_hud.gd` `setup(acts)`, `scripts/acts/score_screen.gd`, `scripts/acts/score.gd`): THREE ACTS / JUST THE PARTY (`Settings.acts`, saved). HUD: time left, todo list, while carrying what it is and "P: put down"; at the door of a flatmates' room a meter with its percent and what is in it (act 3: which pieces wait inside); an outline where the carried piece belongs. `score.gd` `static func count(fun, drunk, danger, stress, aura) -> int` = clampi(round((fun + min(drunk, 100) - danger - stress) / 2 + aura / 5), 0, 100). Score screen: the five parts one by one, the total, new statues, then the morning chat (`recap.gd`) as the ending does.
- **J, statues** (`scripts/acts/trophies.gd`): one table (name, type, title, text, rule), counts per night from `party.happened` and the games, in every real night (not practice, not tests) with or without acts; `new_ones() -> Array`; won ones in `Settings.statues`; shelf on the wall in Nico's room with empty places; page in the menu (I leaves the hook "STATUES").

### Wave 1b: second round of designs (2026-12-26, after the user's first pick)
Picked for good: Marc LOOKS[1], sofa 1 with a longer short part, flat TV of set 2 on the sideboard of set 1, both morning films by turns. Everything else below in THREE new versions, shown on one page. The rules of this round (above) apply. The user's words count more than ours; no extras nobody asked for.
**The attic living room (level 2, floor y 6.0)**: x 5.8..15.98, z 5.7..14.8. East: the wooden rail with posts ("the beams", face at x 15.98). South: the window wall; out of it comes the chimney block x 13.2..16.5, z 13.35..14.8 ("the little wall"). North wall z 5.7: door to Room 8 at x 8.25 (1.35 wide). West: wall x 5.8 with the stair door at z 6.7 and the bathroom door at z 12.3. Slanted ceiling, cross beams at y 10.25.
**Furniture places** (`data/furniture_acts.json`, main session): the sofa sits IN the corner of rail and chimney: `sofa_a1` [15.485, 0, 11.28] yaw -90 along the rail, `sofa_b1` [14.91, 0, 12.855] yaw -90 along the chimney, now 0.95 x 0.85 x 2.1 with its back to the chimney side (local +x) and the arm at its far end (local +z); offset of b in a's frame (1.575, 0, 0.575). Table (2.4 x 1.2) [12.2, 0, 7.0] yaw 0, chairs at x 11.6 / 12.8, z 6.15 (yaw 0) / 7.85 (yaw 180). TV `tv_board1` [6.12, 0, 8.95] yaw 90.
**The two game tables**: beer pong is played on the living room table (carried down to the ground floor hallway), rage cage on a table that waits in the garage. Same measures and cup places as `games.gd` (top 2.4 x 1.2 at 0.76, cup nodes, colliders), so the minigames stay as they are.
**For wave 2** (main session): the walking map is baked before the furniture moves. In act 1 guests-to-be (flatmates, DJs) do not know a table that has been carried to its party place: bake `Crowd`'s region again after a table lands, with `_on_baked` disconnected, or keep flatmates off that hallway.
- Openings open_c / open_d / open_e are seamless: `films/film.gd` `clean_up()` brings DJ gear and party lights back. `before.gd` `setup()` (F) must hide the DJ gear, set `_party = 0.0` on the interior/party_room.gd node and call `crowd.set_party("2:Living room", false)` in the same frame, or the picture jumps.
- Living room designs `data/living_<v>.json`: `stays` true = stays during the party; false + `by` "player" (at most 4, haul pieces) or "crew" (flatmates clear it away by themselves during act 1, back in act 3). The table in there is only for pictures: the real one is beer_pong 430.

### Wave 2 goes (2026-12-26 evening), what changed since "Wave 2" above; this part wins
- **Picks:** openings open_c / d / e by turns (seamless, see above), living room 1, beer pong on `pong_living1`, rage cage on `cage_garage2` (types stay `beer_pong` 430 / `rage_cage` 431), statues in `scripts/acts/statues.gd` (one list for everybody). Act 1 lasts 4:00.
- **What is carried:** `data/furniture_acts.json` (sofa 2, chairs 4, TV) into flatmates' rooms, 430 from the living room to the ground floor hallway, 431 from the garage to the 1st floor hallway. In act 3 all of it back. The rest of the living room (`data/living_decor.json`): `stays` = always there; `on` = goes with its sofa; others = `acts.crew()` (id -> node): flatmates clear them away in act 1 and bring them back in act 3.
- **F** also owns `scripts/acts/crew.gd`: `extends Node`, `func setup(acts: Node, back: bool, secs: float) -> void`: two or three free flatmates take the crew pieces one after the other (walk there, pick up, carry out of the room, piece hidden and without collision; `back` = the other way round, all hidden at first), spread over `secs`; `func finish() -> void` = all done at once; they are in `acts._busy` while at it and give way when `haul` needs somebody. G uses the same file with back = true.
- **I**: the texts of the todo list come from `part.todo()`; menu gets the buttons, the page STATUES itself is J's `scripts/acts/statue_page.gd` (`extends Control`, `signal closed`).
- **H** also writes `data/acts.json` by the instructions in `tasks/acts/gemini_texts.md` (stands in for Gemini; format as given there; flatmates' names exactly as there).
- **K, trophy shelf** (`scripts/props/trophy_shelf.gd`, types `trophy_shelf1..3`; `scripts/tools/shelf_shot.gd`): wall furniture for the eight statues, `static func fill(shelf: Node3D, won: Array) -> void` puts the statues with these ids in their places (order of statues.gd), an empty place shows that something belongs there. Room 5 = Nico's room, 1st floor.
- (Since then: the shelf also hangs in the menu, `menu/stage.gd` `_hang_shelf`, page "statues" = `acts/statue_page.gd`; type from trophies.gd SHELF.)
- **J** places the shelf (type `trophy_shelf1` until the user has picked) in Room 5 in every night and fills it from `Settings.statues`.
- acts.gd, haul.gd, pair_carry.gd, statues.gd, loader.gd belong to the main session: need a line there, write it in the report. Everybody else edits only the own files; exceptions are named in the prompt.
- Tests: `tasks/acts/flow.sh`, `tasks/acts/carry.sh`, `tasks/coop/solo.sh` must stay as they are (0 wrong, SOLO SAME). Own new tests short, headless, in `tasks/acts/`.

## Bug round after the first full night (2026-12-27). Plan: ~/.claude/plans/i-just-played-a-giggly-globe-of-2ab0c304-abde-4430-90e4-e9519a4cabe3.md (approved, it is the spec)
The rules of "Round three acts" apply (own files only, no git, no focus / keyboard / sound, every Godot run through `tasks/coop/slot.sh`, under a minute, at most 3 pictures looked at, report at most 10 lines). Run tests that do not depend on each other at the same time.
- **Room designs** `data/rooms/<room>_<v>.json` (v 1..3): entries as in `data/living_1.json` without `stays` / `by`. An id of `data/furniture.json` moves that piece (nothing there may be removed), new ids: 2000 + 100 * room + 30 * (v - 1) + 0..29. Pictures: `scripts/tools/room_shot.gd` (header), test: `tasks/acts/room_fit.sh 6,7,8` (must say ok for every design). New things: `scripts/props/rooms_a.gd` (rooms 1-4) / `rooms_b.gd` (6, 7, 8).
- `party.gd` belongs to the main session; done there: event "nagged" (6 aura), AFTER_SOBER (half as fast in act 3).

## Three acts for co-op (2026-12-27). Plan: ~/.claude/plans/i-just-played-a-giggly-globe-of-2ab0c304-abde-4430-90e4-e9519a4cabe3.md (approved, it is the spec)
The rules of "Round three acts" apply (own files only, no git, no focus / keyboard / sound, every Godot run through `tasks/coop/slot.sh`, two games `slot.sh -2`, about a minute, independent tests side by side, at most 3 pictures, report at most 10 lines).
**What is there (main session, tested by `tasks/coop/acts.sh carry|change|leave`):**
- Every computer loads the same house in every act and has "Acts" with `haul`, `part`, HUD. **The host runs clock and rules; on a client (`Net.client()`) `part.setup()` runs, too, and must only build what is seen there: no rules, no random choices, no flatmates sent anywhere.** Alone nothing may change.
- `Net.next_act(n)` (called by `acts.next()`) takes everybody to the next act; the clients get `Settings.night.places / late / done` only. `Settings.night.own` (host): peer id -> drunk, stress, aura; they come back in the next act by themselves.
- `await Net.meet("name")` on every computer: goes on once all are there (alone at once; one name once per act). The loader uses "film" just before the act begins.
- `Net.tell(player or null, "Part", "net_x", [args])` host -> client(s) and `Net.ask("Part", "net_x", [args])` client -> host (runs with `Net.who()` = that player; on the host / alone it is called directly). Any node name under "Acts" works ("Part", "Mess", "Crew", "DjSetup"...); the script's `const NET := [...]` must list the method. Args: plain values.
- `acts.todo()` = the list for this computer's player. The host builds one per friend with `Net.as_player(p, part.todo)`, so `part.todo()` must use `Net.who()` for what is personal (the nearest place) and may not have side effects. `acts.left`, `acts.running` are right on clients; signal `over` fires there, too. `acts.end()` does nothing on a client.
- `haul.gd`: `carrying` / `put()` = of `Net.who()`; `in_hands(id)` = anybody; `carries` peer id -> {...}; `put_all()` = at the end of an act, always works; `set_locked()` on the host reaches all; `away(id)` / `place(id, xf)` (host) when a flatmate carries a piece. `pieces`, `fill()`, `locked()` are right on clients.
- Things: `Catalog.make()` props and hotspots of the host appear on clients by themselves (`net/mirror.gd`); home-made nodes with `Net.mirror.add / update`; a client's click runs on the host with `Net.who()`. PLACED furniture is not mirrored: moving, hiding or showing it needs a message.
