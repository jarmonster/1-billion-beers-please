# Lessons

- PS1 vertex snapping (xy in clip space) makes depth inconsistent between meshes, so overlapping or touching surfaces poke through each other. Fix it once in the shader: write DEPTH from the true triangle plane (cross(dFdx(VERTEX), dFdy(VERTEX)), intersected with the pixel's view ray). Also never leave coplanar same-facing faces of different materials, and keep hidden geometry (ramps, knee walls) clear of visible surfaces.
- In Godot 4.6 Forward+, a shader that writes DEPTH needs `rendering/driver/depth_prepass/enable=false`. Otherwise the prepass and colour-pass depths disagree, and outline artifacts appear along triangle edges.

## Snapped geometry: cracks at seams + warping on big triangles
- Screen-space vertex snapping opens 1-snap-pixel cracks wherever pieces only *touch* (T-junctions, thin planes abutting). Fix: let pieces interpenetrate (attic walls rise into the roof between soffit and slate) or overlap coplanar same-material faces (world-space UVs + exact depth => seamless).
- Large triangles warp badly with affine UVs and wobble hard. Cut big planes to ~1 m cells; clip polygons on a shared grid so neighbouring cells share cut points (no internal T-junctions).
- Snap to the real render grid (320x240), not half of it.

## Headless Godot test runs
- Always bound them: `--quit-after N` plus a shell `timeout`, and never use a test driver that can error every frame without quitting. A runaway headless run filled the disk (2026-12-21).

## Doors and the crowd
- The navmesh ignores door leaves: an open leaf wedged guests against the wall. `door.gd` leaves are solid only while (nearly) shut; a bathroom door may lock only once the guest is at the toilet, not when they cross the room edge.
- Carried items must not use `psx.gdshader` (world-space textures swim): `player.gd` swaps to `psx_held.gdshader` while held.
- Anything the player can touch needs collision as solid as it looks: gable inner walls, attic slopes, stair soffits and garden trees had none (`h.solid` is false while the neighbourhood is built). Re-run a walk/jump probe after geometry changes.

## People and the player
- People are on physics layer 13, the player on 14: they never collide. `player.gd` `_squeeze` slows and steers the player round group "characters" instead. Only sprinting into someone counts as a bump (`brain.gd`).
- psx materials take `tint` as linear: pass `color.srgb_to_linear()` for dark colours, otherwise brown turns orange.

## Meters and scenes (round 11)
- Check a limit when the value changes, not after the per-frame drift: a meter at 100 had already decayed below 100 when it was tested, so the limit never fired (`party.gd` `_hit`).
- Big scenes share one stage (`party.take_stage` / `leave_stage`); release it and unfreeze the player on every path, Esc included.
- A third-person fighter hides the opponent: put the camera high and to the side, give the player's fighter short hair and a plain top.
- Flatmate errands from the attic to the garage and back take over 120 s of walking: size timeouts for the longest route.

## Round 12
- Balance is measured, not guessed: a headless script playing 10 simulated minutes (nobody plays / every job done) and counting party events. Guest fights alone had pushed danger to 100.
- Hero meters run from 1 to 5. Put scales into the contracts.
- New residents use shared resources too (7 flatmates kept all bathrooms busy). Check occupancy after adding people.
- A walk target in front of a crowd is not always reachable: accept "close enough" and retry before giving up.
- Delegated work must not depend on the player's state (flatmates have their own kitchen key).
- Test scripts must set `current_scene`, several jobs look the house up through it.

## Round 13
- Recorded sounds: originals in `sound_effects/` (m4a, Godot cannot read them), used copies in `sounds/*.ogg`. Phone recordings start with a button click and up to 1 s of silence: cut by hand at the real onset, then level them. Homebrew ffmpeg here only has the native `vorbis` encoder (`-c:a vorbis -strict -2`, stereo).
- Guests never fight each other (user's decision). Danger comes from volume, windows, shoves and confrontations.
- Round 14 state: ONE kitchen key (`jobs.move_key`, `key_at`), `jobs.locked` during the shot shift, fights only through `party.fight_wanted()` / `fight_ready()`, flatmates' posts through `posts_job.gd`. E = inventory only, both mouse buttons interact.
- Balance check: `sim5.gd` idea = 10 simulated minutes idle / solo / team / loud. Targets: idle loses in 2-3 min, solo around 6, team survives.
- Flatmates' texts: no pet names, hearts, winks or kisses (user finds it weird).
- House sound: ONLY the user's recordings, never generated music. `party/crowd_sound.gd` plays `sounds/crowd_<n>.ogg` in zones (main + second clip), and a zone takes another clip whenever one ends, `sounds/balcony.ogg` stays on the balcony; LEVEL = everything. New clips: level to -20 dB mean, blend the loop ends (originals in `sound_effects/`).
- Characters need `wall_min_slide_angle = 0`: otherwise they stop dead at posts they walk nearly straight into (stair landing).
- Job `calm` (danger >= 40, calm_job `START`): guests leave windows and knobs alone while it is active; one flatmate does the music, another the windows.
- Start of the game: menu -> `scenes/loading.tscn` (`scripts/intro/loader.gd`: group chat over the loading main scene, intro shots, camera into first person) -> `door_shift_job.open_night()` with 4-7 people already in line. Until then Jobs/Player are disabled and the stage is "intro". `scenes/main.tscn` alone still starts directly (tests, shot.gd). "Play again" goes through the loading scene too.
- Tasks are paper tickets (`scripts/jobs/tickets.gd`); drunk momentum and view lag are constants at the top of `scripts/player.gd`. The player's look in the intro is `Templates.HOST`.
- Picture filter: autoload `Fried` (`scripts/fried.gd`, `shaders/fried.gdshader`), layer 5 under the HUD; `STRENGTH` 0..2 is the one knob. Full-screen minigames get their own copy in `jobs.play`.
- Full-screen minigames switch the world off; the party's sound goes on muffled (`jobs._music_through_the_wall`, `muffled` in `party/sound.gd` + `crowd_sound.gd`).
- Player voice clips: `hurt`, `huss` (about every 5th sprint), `yes` (cup sunk, unclogged, brawl won): `Sfx.play_any`.

## Rounds 17/18
- Receivers: fresh one first, one click swaps it for the hot one (burnt one lands in the hands), burnt one back to the garage.
- Guest card = swipe card (drag, A/D, buttons); the user likes the feel, leave it. Beer pong: two balls per turn, balls back, `HEAT` in games/fire.gd.
- Difficulty: BABY_PACE + BABY_HURRY (jobs.gd) give about 2/3 of the jobs; stretching the times alone gives ~80%, because the refill rule (MIN_OPEN) compensates. PRO_* in party.gd.
- The recap (party/recap.gd) only says what is in party.tally / job_log: new things worth teasing about need an event (may be `{}` in EVENTS) plus texts in data/recap.json.
- Bathroom windows never open. Panes in house_builder walls are thin for every material but the wall's own.
- jobs/phone.gd rewrites the text of shaders/fried.gdshader for the hand: change both together.

## Round 19
- Tutorial = `Settings.practice` + scripts/tutorial/coach.gd (Nico's chat, tasks, ratings) + jobs/guide.gd (arrows, frames, button labels); texts in data/tutorial.json. New jobs need an entry there and a start / drop in coach.gd.
- Pause menu: minigames call `ask_give_up()`, override `give_up()` for own results; never set result flags before the player confirmed.
- Labels created in code: set the size after add_child (and clip_text), else they keep the width of the default font size and centred text is off.
- Real key presses can be tested in the background: `tasks/quiet/godot.sh` + `Input.parse_input_event`; go by the menu's `page`, not by time. Choosing a level in the menu saves settings.cfg: put the user's file back afterwards.
- Cool players (party.is_cool) are only attacked by aggressive 5: every caller of `fight_wanted` passes the meter.

## Round 20
- Anything that clears a warning (e.g. `sober_left`) belongs where the meter changes (`party._move`), not in the per-second part of `_process`: that stands still during talks and games.
- Guide / path goals: take the floor from `L.level_at(goal.y)`, never from the player's height, else the path stays on the player's floor.
- Beer pong cups stand 9.5 cm apart: a miss must be checked with `cup_at`, or it sinks in the cup next to it. NPC runs are damped by `NPC_RUN` in pong_game.gd.
- "Room 5" is called "Nico's room" in every text the player sees; the key in layout.json and code stays "Room 5".
- Receivers: at most 5 per night (receiver_job `MAX_NIGHT`), not in practice. Quiz talks have their own timer (`QUIZ_WAIT`), without a game afterwards.
- Fights: input during another move is remembered (`_order`, `REMEMBER`), and what the player saw when clicking counts (`_saw_open`). Every hit and block needs a visible and audible answer (`_mark`), else it reads as "didn't register".
- Nico's messages are spaced by reading time (`coach._reading`) and wait while a minigame runs. Menu labels: `_spread` keeps them apart.

## Phone (round 21)
- One group chat "The House" plus, in the tutorial, Nico's (`phone.pin`). Handing out work is always two steps: `_todos()` (what) -> names (who, only those who can, best first). No "On it" / "Can't": answers without an effect confuse. New helper tasks need a short verb phrase in data/messages.json "todo" (fits "Juan, can you ...?" and 116 px).
- `phone.message(from, text)` has no replies any more; `phone.announce(job)` writes the job's message; `phone.show_chat(who)`.
- The lesson at the start of the tutorial is data (`data/tutorial.json` "lesson": say / answers / until), played by coach.gd `_begin_step`.

## Stress, streaks, knocking (round 22)
- Stress reaches every timing game through `party.strain()` (0..1, linear, soothed by drunk) -> `focus()` (green zone 1 .. 0.3) and `lag()` (0 .. 0.18 s between click and action). Minigames call `focus()` / `lag()` of minigame.gd; aim.gd asks the party itself. A new timing game must use both.
- Aim bar: green = sinks, yellow = 50/50 (`COIN`), red = misses. fire.gd `HEAT`: green multiplier 0 from streak 5 = the sixth cup in a row. Misses go through `_miss()`, which keeps them out of the next cup.
- Events that need a free room must wait for one (couple_job `_hunt`), not complete with false at once: bathrooms are taken much of the time, and a silent fail looks like "the event never appears".
- Crowd clips: lists `CLIPS` (everywhere) and `BAR` (only the bar on Nico's balcony, no crowd clips there); each zone hears all of them before one repeats (`_bag`), long clips give way after `TURN` s. New clips: trim silence, mean -20 dB, ogg stereo. This ffmpeg has no libvorbis: `-ac 2 -c:a vorbis -strict -2`.
- unclog.gd builds its set from the layout of `ctx.key`; test with `-- --minigame=unclog --bath=0|1|2`.
- Scene check of loading / tutorial: they load main.tscn in a thread, so a short `--quit-after` prints false parse errors.

## Breakdown, tables, receivers (round 23)
- `party.meltdown`: stress 100 sticks until `calm_down()`; nothing may lower it through `_move`. Bathroom "1:Bathroom" (the only shower) is kept free of the couple meanwhile.
- Bottles near beer pong / rage cage: ask `scripts/games/zone.gd` before putting anything on the floor or a table; `Zone.clear()` runs when the player joins a game.
- Receivers are the player's job alone and are carried at walking speed (`no_sprint` = no CARRY factor); crates stay slow.
- Brawls have no hearts; the health bars are the only meter. Champion: 4 falls, 45 s more.
- Tutorial: newcomers get data "order" one after the other (coach `_run`, `_queue`); a new task needs an entry in "tasks" AND "order". A task that cannot start is queued once more at the end (`_cannot`).
- Phone messages drop in as a banner that phone.gd places itself. Liver, head, FUN and DANGER are on hud.gd `_front` (layer 22, before the arm with the phone); hide the HUD with `hud.layer.visible`, `_front` follows.
- Talks: acquaintances 75 % questions / 25 % challenge, drunks 35 % rambling question (talk_job.gd); tests and tutorial use `force()`.

## Keys, avatar, 3D meters (round 24)
- Keys are rebindable: `Settings.down / hit / key_name / fill("{phone}")`, never KEY_W & co. Texts in data/*.json use `{action}`.
- One look for the player per round: `Templates.avatar()`; player.gd `_ready` draws the new one. Guests of a given gender: `Templates.guest(rng, female)`; names come from talk_job `_name_of(hero)`.
- Stress is hidden (`party.BREAKDOWN := false`): no meltdown, no shower scene, nothing on screen may name it.
- HUD meters = scripts/jobs/organs.gd (style 3, picked by the user) + boombox.gd (fun) + head_fx.gd (steam, blast). They are fried twice on purpose. The head lifts off while the phone is up (`apart`). `hud.point_out(meter)` for explanations.
- Designs: show the user pictures at true proportions with ALL states, keep the approved version's code (copy it) before adding to it, and add only what was asked: a thick PRO line made the approved liver look like another model.
- Tutorial: "Teach me" = everything on rails, "I've done this before" = FLATTASTIC (scripts/jobs/chore_app.gd). Phone: arrows + Enter only.
- Fight: breath bar, spam loses against everybody from the jabber up; tune with the two bots, not by feel.
- Fog outside: scripts/outside_fog.gd; party_room.gd owns the fog in party rooms.

## Blackout, close call (round 25)
- Drunk 100 fires at once, even while `jobs.busy`: drunk_fx.gd stops the running minigame (`jobs.current`), fades to black, then gives it up. The shot shift ends through `door_shift_job.pass_out()`. Fun and danger limits still wait for a free stage.
- Close call at rage cage: `party.event("close_call")` only raises the hidden coolness (`COOL_CLOSE`).

## Aura, bar, tutorial, meters (rounds 26 and 27)
- A click handler must not set the mouse mode after calling `interact()`: what it opened may need the cursor (player.gd `_unhandled_input`).
- `party.DRUNK_MAX` = 110 is the blackout; the HUD shows it as a full liver. Open jobs beyond the first cost fun (`LOAD_FUN` by difficulty) and add stress (`burden`).
- Coolness is called **aura**: `party.aura`, `gain_aura`, `has_aura`, events in `AURA`; aura_fx.gd draws it, only warm and bright. Police and talks are milder with it.
- Time to answer always goes through `party.answer_time(secs)`.
- Meters: liver and head tilt, they do not spin; the head hops with stress (`strain`), danger = fill, steam, shaking. Woozy liver: liver_funk.gd.
- Bar orders are thought bubbles (thought_bubble.gd), questions in data/bar_talk.json. Finding an item: `ItemGet.show(...)` (item_get.gd).
- Tutorial: no skip and no "Next"; three tries, then Nico does it. New tasks need a way to repair themselves.
- Local HTML for the user: embed images as data URIs, the browser blocks neighbouring files.
- No long playtests by agents: the user plays the game. Parse check, targeted tests of a minute at high speed, then hand it over.

## Highlight, kids, phone, trick shots (round 28)
- A highlight that only adds a fixed colour vanishes on white things: lift the object's own colour (screen texture x 0.7) plus a rim. Measure lit against unlit pixels; the fade runs in real time, so wait 0.8 s, not 20 frames.
- Tutorial `_fence()` switches hotspots off outside their task: anything the player can put back (kitchen key) must stay allowed in `_fits`, or it is dead afterwards.
- Generated sounds are rendered to files, never computed at the click.
- The phone does not block walking (player.gd polls keys); walking keys bound to arrows are ignored while it is open.
- Kids (template meta `kid`): no shot, drink, cigarette, flirting, fight or drunk pose anywhere; every new guest activity must skip them.
- Recordings of the user: trim, convert to stereo first, then level to -18.2 dB mean (levelling mono first ends 3 dB too quiet).
- `character.lean_on`: the helper sets `global_transform = Character.lean_spot(helper)` every frame.

## Task drain, combo edge, carry, kids (round 29)
- Every open job drains (party.gd `TASKS`: meter, rate, time to all red); the ticket's colour is the same `heat(id)`. No LATE stamp.
- Combo edge: the user picked real fire, slightly deep-fried (`fire_edge.gd` FRY). Flat zigzag flames looked cheap to them; show several designs as GIFs in one page and let them pick.
- The F notes are gone from the game (round 38, user's wish); feedback/notes.json holds the old ones, all done. Feedback now comes in the chat.
- Whoever waits in a line hides whoever stands behind: small people need a step aside.
- `docs/designs/combo_edges/unused/*.gd.txt` = the designs not taken.

## Round 30/31 (loading, clicks, PRO)
- Loading in slices: `scripts/pace.gd` reads the night's files one after the other in the menu and builds the house over many frames
  (`if Pace.due(): await Pace.rest(self)` between steps; only while `Pace.on`, else everything builds at once). New slow build steps need such a line.
- `SurfaceTool.append_from` and `PrimitiveMesh.get_mesh_arrays` fetch the mesh back from the graphics card (ms each, cheap headless): use `scripts/merge.gd`.
- `player.aimed()` also takes targets a few pixels beside the crosshair, `aimed(true)` only the exact one. A click that can do nothing must say why.
- Something that pauses during games and shifts (PRO countdown) feels like it does not exist: let it run on and hold shortly before the end.
- While the user plays, edit a copy of the project; copy back only when the game is closed (scripts load lazily).
- Order bubbles: the user picked the puffy 3D cloud (white, grey, dark, rain, thunder; never red). Unused designs: `docs/designs/bubbles/*.gd.txt`.
- Guests are 15 to 30; 15-17 ("kid" cards, real age shown) never get in, a drink, a shot or any adult job. The age on the card is the only sure sign.
- `main.tscn:12 Parse Error` in a test only means Godot quit while the scene was still being read: use `--quit-after 120` or more.

## Round 32 (danger, ambulance, keys)
- `party.stage != ""` also held while a guest was only walking over (up to 25 s): Tab, E, the key scene and new jobs died silently. Ask
  `party.hands_free()`; whoever takes the stage sets `party.easy` until they stand there.
- Danger: turning people away never lowers it. At 100 it locks (`raided`), the head blows up when the police are there (`cops_here`), only
  `police_left` (talk won) ends it. Passed out for 100 s = ambulance (+35), second one ends the night.
- A job with `random := false` never comes as a ticket (bar shift). Ticket and running shift are different: `modules["bar_shift"]._on`.
- The event picker prefers jobs that have not come up for long (`jobs.gd _weight`). Check new gates with a simulated night.
- New generated sounds go into `scripts/tools/gen_sounds.gd`; run it with the name only, without a name it rewrites the random ones, too.

## Round 33 (blanket)
- Something laid over a body (blanket, cover): never fixed boxes. Measure the body once it lies still (worker thread, `ambulance.gd`/`medic.gd`), lay
  the shape over it with a gap, reveal it with a moving hem instead of scaling, hide what is fully covered.
- Godot's `--check-only` does not know the autoloads and always exits 0: load the script in a headless run instead.

## Round 34 (fun formula)
- Fun = music minus open tasks, times the aura factor: everything is in the first block of `party.gd` (`fun_rate()`, `tick()`). One-off fun is
  written in minutes of medium music (`minute()`, about 7.5 fun), never in points; finished tasks give aura, no fun.
- Balance by the recorded nights (`feedback/nights/`, format `tasks/NIGHTS.md`) and `tasks/simulate.py`; F7 shows the live rate. The balance site is gone.
- A simulation must contain what happens to somebody who does nothing (unanswered talks, leaks), or it promises too long nights: compare it with
  headless nights of the real game (`--fixed-fps 30`) before choosing a number.
- The clock runs on in games: whoever adds a full-screen game (`overlay = false`) gets it for free from `jobs.gd` WorldClock; new timers belong into `tick()`.
- A volume that creeps by itself needs slack in every "is it quiet?" check (calm_job.gd AGAIN).
- GIFs shift the colours of the meters (256 colours): show stills next to them.
- Godot 4.6 can lose a baked navigation mesh in its async region update (from the second round of a session on): no crowd, flatmates and shot
  table queue at the origin. `project.godot` [navigation] therefore turns the async iterations off, and crowd.gd `_on_baked()` never goes on without the map.
- Test the way a player goes: menu -> loading -> round, several rounds in ONE process and in a window (`tasks/quiet/godot.sh`); main.tscn alone hides this.

## Round 35 (arrest scene, Beater, bar patience)
- Film cameras: test every actor along the whole path of the shot, not one ray at its start; move the scene if no camera has a clear view. The
  driveway's end has an invisible wall (z 20.7) that rays hit. `crowd.keep_clear(areas)` keeps guests out of a scene.
- Police car = `scripts/props/police_cars/beater.gd` (+ `kit.gd`); the four other designs are kept in `docs/designs/police_cars/`.
- Shorter shifts must not shorten patience: several guests join at once, so they also ran out at once (danger +16 in one go).

## Round 36 (night length, leaving, key, bar slot)
- BABY / NORMAL are won after 10 min ("SURVIVED", `party.NIGHT`); PRO is endless, gets harder (`hardness()`), best time per player in `Settings.best`.
- Guests always reached the street, but one at a time and without the detailed ones: a change nobody sees does not exist. They now leave in groups
  (`crowd.leave_group`), the count follows `party.target_share(fun)`.
- Bar shift: ONE mandatory shift per night (270 s; PRO every 420 s), player only and tied to the bar. All others are optional, flatmates may do them.
  "Mandatory" from the user was about one shift, not about abolishing the rest: ask before removing something that exists. Optional shifts are a steady
  source of fun; without them nights were clearly shorter in `tasks/simulate.py`.
- Pale smoke vanishes on cream walls: blue-grey and nearly opaque reads from the far end of a hallway.
- At fun 0 `party.over` is set and a running game is closed; `event()` then counts nothing, so no false "lost" game in the recap.

## Round 37 (endings, conversations, hands, fridge)
- First-person tubes (`player.gd _loft`) are capped at both ends. Vertex snapping folds edges, so `psx_viewmodel.gdshader` draws back faces, too
  (as skin). Test for holes: paint back faces magenta and count pixels per pose, instead of looking at screenshots.
- A screen drawn for the first time freezes for seconds (the driver compiles it; it was not the textures or the glow). Draw it once out of sight on
  the loading screen: `ending.warm()`. Timings only count while no other Godot runs (load 20 turned 60 ms into 700).
- Conversations: `party/talk_stage.gd` picks a place with a free line to the face, `player.hold_talk(who)` ties the player and follows the face.
  `frozen` alone only stops the keys: pushes and momentum go on.
- `_run()` in police.gd skips everything while `_cine and _skip`: whatever must be seen has to come after `_cine = false`.

## Round 38
- Carrying, the user's picks: crate by the short sides (held low), receiver squeezed between both hands (tilted), drunk guest dragged by the arms. Grips live in `carry_grips.gd`; the other designs only in `docs/designs/carrying.html`.
- Phone open: the three meters stack left of it (`organs.gd` CUTS / LIFT, one entry per meter). Notes, the pointing arrow and the aura text follow LIFT; anything new near the meters must too.
- `feedback.gd` is only the crosshair now, the F notes are gone. Other scripts still use `Feedback.layer` and `Feedback.minigame`.
- Dragging (`drag_guest.gd`): the body is towed behind the grip like a trailer, never fixed to the view; when the player looks away the whole arm sinks straight down (blending its rotation swept it across the screen). Flatmates still use the over-the-shoulder way.
- A flatmate dropping a guest halfway is no bug: Juan & co. fail by chance (`flatmates.gd` MATES `fail`).
- Arrival with a dragged guest (user's wish): as soon as their hips are in the open (any balcony, driveway, garden) it runs by itself: `fresh_air_job.gd` step -> hoist -> slide, with the old pull_up / sit_wall animations. Only the house body counts as a wall, never the bar or furniture.
- Flatmates never coming back (round 38): `puke_job.gd` restarted wipe() whenever they paused near the puddle on their way past, wipe holds them, for ever. Never start a holding animation on somebody whose Brain is `moving()`. Safety net: `tasks.gd` Errand `_unjam` (5 s without progress).
- While the player drags somebody (`player.leaning`), no guest may start a talk: it made them drop the drunk, even in the middle of the wall animation (`talk_job.gd _player_free`).
- Night logs: `by` only names who finished a job. Read rooms and speeds before saying what the player did not do (a drag is about 1.6-1.9 m/s).

## Round 39
- A mesh hung on the arms (own thumb of a grip) is hidden and reused, never freed: drag_guest.gd holds on to the arm meshes and its `end()` stopped half-way at a freed one. Loops over nodes that may be gone are untyped (`for mi in d:`), a typed loop variable already raises the error.
- Who asks `_act == ""` for the right hand must also allow "puff": that is the LEFT hand's act.
- A test with "0 FAIL" can still have script errors in its log: count both. (`Settings` calls the running key "run", not "sprint".)
- Shader of a thing that first appears mid-game: add it to warm_up.gd `_effects`.
- `jobs.active[id].where` is the place of the NEXT STEP (puke: the fridge with the key). Whoever tells the player where a job is asks the module's `place()` first (phone.gd `_place`, the puke ticket's title).
- A timer in a node of the main scene stands still during full-screen games. What must go on counts by `jobs._clock` (ambulance.gd).
- Something on the bar counter must be clickable from both sides: from the bartender (bar-local 0.3, 1.6, -0.1) the "Take a shot" box hid the cigarettes. Test click boxes with a ray from where the player stands (also pinned in a shift).
- Table games: Esc leaves at once (table_minigame.gd ask_give_up); leaving before the first throw (`threw`) costs nothing.
- Ragdoll (character/ragdoll.gd, dragged guests): Verlet points on the joint rig, no Skeleton3D. On the stairs only the treads (fresh_air_job._tread) count as floor: a ray also finds the ramp and the slanted top of the railing. Pull the whole trunk, not only the hips, or friction holds the body back. Trunk and arms ignore walls (the towed "puck" keeps them clear), only head and legs collide.
- The stairwell belongs to no room: "outside" must exclude L.STAIRWELL (a guest was sat down on the ground-floor steps).

## Quiet test windows swallowed the user's clicks (2026-12-24)
- The invisible windows of `tasks/quiet/godot.sh` were meant to let clicks through, but Godot switches `ignoresMouseEvents` off again every frame. While an agent took pictures, the user's left click was dead in the running game. Fixed in `quiet.m` (always on; measured with a diagnostic dylib).
- "An input is dead" in two places with separate input code = look outside the game first: what else was running at that minute?
- Tests beside a running game also halved its frame rate (8 GB Mac). No tests, headless or not, while the user plays; `godot.sh` refuses, headless runs: check `pgrep -fl "MacOS/Godot --path"` first.
- Frame rate of a recorded night: how late a row's `t` is after its full second is on average half a frame; since round 44 also the column `frame` (longest frame of that second, ms).

- **Preview pages (2026-12-24):** always embed pictures/GIFs in the HTML as `data:` URIs. A page that loads files next to it (`src="gif/x.gif"`, `<video src>`) shows no animations when opened from the Desktop in the user's browser (Dia).
- **Builds (2026-12-24):** the game reads `sounds/**` raw (`load_from_file`), so every sound's `.import` says `importer="keep"`, else it is missing in an exported build. New sound: `printf '[remap]\n\nimporter="keep"\n' > sounds/<file>.import`. Build: `<godot> --headless --path . --export-release "macOS" "builds/mac/1 Billion Beers Please.zip"` (and "Windows", `builds/windows/... .exe`).
- **Never write DEPTH or use `discard` in a world shader** (M1 and most laptop chips): it switches off hidden surface removal, so every wall behind a wall is lit and painted. psx.gdshader did (exact depth): it cost two thirds of the picture time. The same depth can be set per corner in vertex(); rare dithering gets its own shader (character.gd `ghost_shader()`).
- Two players tied side by side (`pinned`) must not block each other's clicks: player.gd `_under()` skips them.

## Speed of the split screen (2026-12-26)
- The load is triangles, not pixels: half the resolution gained nothing. One mesh or MultiMesh over the whole house is always worked out in full, cut it or fill it per picture.
- `get_image()` waits for the chip. Fetched right before the NEXT picture is drawn, the scripts run meanwhile.
- Copies that each choose their own rate steal the chip from the slowest one: one rate for all.
- `Engine.get_frames_per_second()` is up to a second old: after a change of the rate wait before judging it.
- Never `quit()` while things load in the background (it hangs in WorkerThreadPool): a hidden process kills itself.
- A steady 60 pictures/s says nothing about smooth walking: measure how far the eye moves from picture to picture, with a wobbling thumb, at guests and walls (`tasks/local/walk/`). Never guess positions ahead from the speed; one step per picture.
- Soften what the player WANTS, before the collisions, never what is left after them. And look at the raw steps (asked / moved / hits) before believing a cause: `wall_min_slide_angle` does nothing in grounded mode, `floor_block_on_wall` was it.
- Two programs with 60 pictures/s each are not in step: count the pictures shown twice, and lock one to the other. Check the measuring script on a case with a known answer.
- `Camera3D.cull_mask = ...` resets a perspective set through the RenderingServer (tall.gd): widen again after it. And when the user says they SEE something, compare real pictures, not the game's own variables.
