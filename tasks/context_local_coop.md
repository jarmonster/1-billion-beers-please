# Local co-op (one screen, phones), progress. Plan: ~/.claude/plans/prancy-squishing-jellyfish-of-c6581a66-c34f-4a10-b1da-4a78c77b72ea.md, contract: end of agent_brief.md
- 2026-12-25 step 1 (trial) + step 2 (designs) built. STOP: waiting for the user's try with real phones (Wi-Fi, hotspot without internet) and the pick of design A tape / B plain / C dartboard (`data/pad/`, start page designs.html = `pad_server.start_page`).
- Start: menu PLAY > TOGETHER > ONE SCREEN, or `<godot> --path . res://scenes/local.tscn`. Test: `tasks/local/two.sh <s> [shot.png]` (2 pretend phones, hidden).
- Found: macOS stops drawing windows nobody sees after some seconds -> pane.gd draws with force_draw, 30/s. GPU is the narrow place: 21 -> 13 ms per picture by a 1024 shadow map and no moon shadows from furniture / crowd (only in panes). Copies would take the focus -> data/local/hide.dylib (tasks/local/hide.m, hide.sh).
- Never put DYLD_ variables in front of `perl` (stripped, Godot then runs unhidden): set them inside perl like tasks/quiet/godot.sh.
- Numbers, M1 Air on battery in Low Power Mode, 2 players: about 25-31 pictures/s each, dips to 11-18 (seen when one opened beer pong), touch to picture 50-85 ms (150 in dips), about 750 MB together. On mains not measured. 3 / 4 players not measured.
- Open for step 3: sound plays twice (music, crowd), shared meters in the strips, lobby look, one big picture only via layout "watch", volume knob has no way out on the phone, key names ("E pockets"), who presses on in ending / recap, two addresses -> two QR codes, exported build not run with it.
- Design B "plain" picked -> data/pad/index.html (done by an agent; not on real phones yet). Step 3 agents: controller done; window/lobby, minigames, sound+HUD running since 01:12.
- "12 pictures/s" was the loading phase behind the chat: net.gd _make_friends called loaded() too early for panes (fixed). Physics 30/s, at most 2 catch-up steps, App Nap off in hide.m. Real opening night: 28-33 pictures/s for both in Low Power Mode. During shared moments panes 2.. draw 3/s (REST).
- 2026-12-25, after the user's first try with two phones: works, "a bit laggy" (battery < 25 %, Low Power Mode on). Wishes: bigger pictures, NO numbers at fun/danger, the danger head turns as in single player. Done: tall pictures (scripts/local/tall.gd, 320 x up to 416, Settings.on_frame()), live 3D meters in the shell (shell_meters.gd), SOLO SAME. Waiting for the pick of docs/designs/split_screen.html (A strip on top = built now, B column, C shelf, D on the pictures).
- Still to do: chosen layout (the head is too small in strip A), tests of ending -> lobby, raid, four.sh; lag on mains power; dance, pour, unclog, volume, rage cage at the tall size by eye; rebuild Mac/Windows.

## 2026-12-25, after the four split-screen designs
- User dropped A-D: **every player has all meters and the clock in their own picture, exactly as in single player**. BUILT: no strip, pictures fill the height (320x~400), `organs.lone`, `shell_meters.gd` and the shell's clock are gone, name tapes at the right above the clock (`NAME`, `_place_tapes()` in shell_night.gd). SOLO SAME; picture of the shell and of a pane in the house seen.
- **"The house is being built..." BUILT:** films A (real house), C (tape and marker), D (bouncy castle) take turns, B dropped. `scripts/local/house_film.gd` plays `data/local/house_{a,c,d}.film` (12 MB in all, prerendered); last one shown is kept in `Settings.splash["house"]`. pane.gd state `up` = the group chat is there, so the finish covers the BEERSOFT logo. Test: `X="--film=c" tasks/local/two.sh 5`, log line "film c: 6.0 s, longest step 65 ms". Sources of the frames: `tasks/local/house/`.
- `solo.sh` may differ only in the leak warning at exit (comes and goes on both sides): that is the same game.

## 2026-12-25, lag and duo jobs (user's bug report)
- **Cause of the lag:** psx.gdshader wrote DEPTH, psx_char.gdshader had a `discard`: no hidden surface removal, 11-28 ms wait for the chip per picture. Now 6-9 ms. Pictures compared old/new: at most 0.6 % of the pixels differ. Helps solo and online, too.
- pane.gd: draws at the end of the step (`_draw_soon`), up to 60 pictures/s, `_pace()` falls back to an even 30; physics stay at 30, `player.gd _glide_cam()` smooths walking. Touch to picture: median 33 ms (was 50-65), on battery in Low Power Mode. At the duo bar about 30-40 pictures/s.
- thought_bubble.gd looks for a place 10 times a second, not in every frame (was a quarter of all script time at the bar).
- duo bar: the partner's body blocked all kegs for player 1 (`_under()` skips players while `pinned`); the click box includes the cloud; `_meant()` serves who wants that drink in the same direction (12 degrees).
- dance: cross on the phone in the arrows' colours, `PHONE_LATE` 0.05 s allowance.
- Tests use ports 8742/8743 (a real phone with the page open took a place), `X="--open=house"`, `--open=duo_bar`, `--open=<job>` skip the shot table. Ending -> lobby checked.
- Still to do: rebuild Mac/Windows versions, `tasks/coop/four.sh`, user's bug round, decision on 3-4 players.
- **Shot table on phones:** the pretend pointer (`pane.gd _cursor`) also moved while looking about in the house, so a dragged card stuck at the edge; now every press starts at CENTRE. MORE button = `page` -> `door_check.other_page()`; a tap before ARM_T counts in a pane.
- **Dance duet start:** `scripts/jobs/dance_sign.gd` (two glowing spots, arrows, sign; mirrored), click boxes as high as a person.
- **Lobby:** design A "front door" picked and built: `scripts/local/doorstep.gd` (small 3D set) + `shell_lobby.gd` (panel, tags). Other designs: `docs/designs/lobby.html`. Not tried with real phones yet.
- **Shot shift cards (2026-12-25):** `door_check.gd` shows up to two tags from the profile's real `meters` (temper only at 5: "short fuse"). User: NO facial expressions or colours that give it away, players have to read; `door_shift_job.gd _book()` gives a nice guest +2.1 fun, dancers (party 4) +2.8, party animals (5) +3.6, and says so ("Emil is in! +4 fun").
- **README pictures:** `scripts/tools/readme/` meters.gd, cards.gd, stage.gd `s_feel`, then make_meters.sh. Split-screen pictures: tasks/local/two.sh with `--shot`.
- **Round gestures + quick lobby + WG board (built 2026-12-25, README pushed 4698ec9, game code NOT committed):** plan file above, contract at the end of `agent_brief.md`. `scripts/local/`: `quick.gd` (question at the shot table), `quick_list.gd` (Flattastic), `wg_board*.gd` (design C). Tests: `P=res://tasks/local/phones_quick.gd X="--openquick" tasks/local/two.sh 70 pic.png`.
- Fixed at the end: minigames hang under root and survived the house change (`jobs.gd _exit_tree`); SMOKE / DONE on the phone (ids `smoke`, `pockets`) back in `pane.gd`; hide.dylib only written when it differs.
- STOP: user's bug round with two real phones. Not tested: real phones, minigames played to the end from the quick lobby, drunk/aggressive/brawl played through, 3-4 players, hotspot, exported builds.

## 2026-12-25, up to four players (copies)
- Built: 2-4 phones, boss = lowest place with a phone, at START the crew is numbered 1..n, only they get back in during the night; lobby shows who is there + one ring; 3 = two on top, one below, 4 = 2x2. Only with 3-4: 30 (else 20) pictures/s, half the shadow map, WG board drawn 416 high.
- Tested with pretend phones: 5th phone and strangers "full", drop and return, night -> lobby -> 4th joins -> night of 4 (START in the same instant as the last READY counts), "phone is gone" / "End the night?" in 2x2, dance with 3rd and 4th player (4 headless games).
- Measured (battery, Low Power Mode): 3 players 30/30/30 pictures/s, 4 players host ~20, others 26-30, touch delay 35-50 ms, about 1-1.4 GB. Not tested: real phones, third player at the duo bar (other agent), "one game, four cameras" (plan section 4).
- 2026-12-25 drinks on the ticket (design D) BUILT: `tickets.gd` (Ticket.set_bar / _draw_bar), `hud.set_bar()` hands over (data now has "job", solo also "tips"/"streak"), the top-right meters are gone (phone "new" badge at the right again).
- Duo shift counts like solo (s._beer / s._long, 8 + 8 at each start, the rest stays after it), any crate any time, shelves all shift, bartender may go at 2 left; `_out` / `_run_out` are gone.
- Test scripts were in $TMPDIR/ticket/ (solo pictures, two-game duo); picture of game vs design: ~/.claude/jobs/9023fc81/tmp/ticket.png. Waiting for the user's round; no commit.

## 2026-12-26: smoking, garden, speed, online
- Built: hold to drink / smoke, cigarette burns down; garden B (`scripts/garden/`, `scripts/props/plants.gd`; A, C, D saved in docs/designs/garden_code); rooms nobody can see are not drawn (`scripts/room_sight.gd`); 3-4 players up to 60 pictures/s (pane.gd DRAWS 60/30/20); online fixes, `Net.VERSION` coop-3, `tasks/coop/slow_net.py`; Jolt, old builds and the double preview deleted.
- Decided: keep one copy per player, no "one game, four cameras". Copies on mains: 4 players mostly 60; on battery with Low Power Mode 20-30. ALWAYS check `pmset -g | grep lowpower` before comparing numbers.
- Not tested: real phones, two real computers, Windows, 4 players with room_sight on mains. Open with the user: commit + push of the game code, F6 cheat panel, about 55 lines of dead code, README (garden, 4 players, holding).

## 2026-12-26: steady rate for four (plan how-can-we-try-curious-lighthouse-...)
- **Built:** one rate for all copies (3-4 players), set by the shell (`shell.gd _think_rate()`: 60 / 30 / 20); `pane.gd _overlap` fetches the picture right before the next one is drawn when time gets short; crowd figures indexed, only the visible ones drawn, a quarter of the triangles beyond 7 m (`extras.gd _draw_seen`); house in blocks, plain shadow shell, bar merged (`merge.gd`). All but the indexing only in panes; solo night identical to before.
- **Measured** (charger, 4 pretend phones): triangles per picture 800-940k -> 200-400k. No limit: player 1 58 -> 80 -> 95 with overlap. 20 ms extra work per step (pretend slow Mac): 20 / 27 / 28 / 24 -> 30 for all, touch to picture 48 -> 65 ms.
- Release build runs split screen: 60 for all four. The very first start takes about 45 s, later ones 2 s until the first picture.
- A copy whose window is gone now ends with OS.kill: quit() in the middle of loading hung for ever.
- **Open:** battery with Low Power Mode not measured (the user has to switch it on), real phones, `previews/far_guests.html` to be judged by the user. Held back: crowd steps 15/s on player 1's copy.

## 2026-12-26: "super laggy" walking in split screen (user, 2 phones), fixed
- Cause (older than that day): 30 physics steps, 60 pictures, the eye between two steps guessed from the speed (`player.gd _glide_cam`, removed). Every change of speed (guest, wall, thumb at the rim) threw the view 10-24 cm and back.
- Now as many steps as pictures (`pane.gd _set_rate`), also for two players, whose rate the shell sets, too (`_pace()` is gone). Run starts at 0.95 of the stick, ends at 0.86.
- Pretend thumb, 2 players: pictures that go backwards 43 -> 0. Four still 60 on the charger, 30 with 20 ms extra work per step. Test: `tasks/local/walk/` (log_eye.py patches a COPY of the game, phones_thumb.gd = P=, even.py reads the csv).
- Waiting for the user's try with real phones.

## 2026-12-26, later: still "very stuttery" with real phones -> turning
- The walking tests never looked at the turning. The page sent looks every 24 ms, pictures come every 17: about 40 % of the pictures got no turn. Now sent with each touch (`index.html`), and `pane.gd _even()` spreads it (house only, about 0.04 s later). Pretend phones: 40 % -> 0 %.
- Recorder: `-- --trace` on the game (or TR=<folder> two.sh), read with `python3 -I tasks/local/walk/trace.py`. NOT yet confirmed with real phones.
- Recording of a real round (1 phone moving, 47 s): pictures an even 60, turning 4 % without a turn, but running went on/off 130 times (thumb lifted and pushed to the rim again), each time the view zoomed 70 <-> 78. User's own finding. Now no running zoom in split screen (`player.gd _physics_process`), solo and online keep it. Waiting for the user's verdict.
- User: "still an FOV toggle from standing to walking". Pictures compared on the spot (walking speed 0): no zoom left. It was the speed: 0 -> 3.2 -> 6 m/s within five pictures. Now `player.gd _momentum()` in split screen changes it by at most THUMB = 35 m/s2 (walk 0.09 s, run 0.17 s, same to stop). Solo and online unchanged. Waiting for the user's verdict.
- User's idea, replaces "no running zoom": the zoom is back, with a cooldown (`player.gd _think_run()`: RUN_IN 0.25 s, RUN_OUT 0.6 s, RUN_FADE 0.4 s; arms, too; split screen only). On their recorded thumb: running switched 28 times in 9 s, the zoom once. The soft speed (THUMB) stays: that part is movement, not looks. Waiting for the user's verdict.
- User: the zoom with cooldown still stutters. No zoom at all for standing/walking/running in split screen; the cooldown is only for the arms now. Their recording at the changes of speed: pictures even (17 ms), speed and turning smooth. Next suspects if it is still there: the arms, the soft speed itself.

## 2026-12-26, evening: stutter at collisions and on the screen (plan there-is-a-fundamental-swirling-fog-...)
- **Corners:** Godot calls off a whole step that touches two walls; with the soft start that was move / stand / move. `player.gd _ready()`: `floor_block_on_wall = false` in a pane (slopes of 55-80 degrees still cannot be climbed).
- **Walls:** the soft speed (`_soften()`, THUMB) lies before the collisions, in the body's own directions; a wall only takes the part into it. Full sliding speed after at most 0.15 s (was calculated 0.4 s and more).
- **Guests:** `_squeeze()` in a pane brakes softly (GUEST_*): 0.78 m/s per step at most, solo 2.3 down and 4.5 up.
- **Screen:** copies and window had clocks of their own, pictures were shown twice / left out. `shell.gd _aim()` measures how long pictures lie there, `pane.gd _nudge()` moves the copy; a second early picture waits for the next refresh (`Copy.pics`). `trace.py` had always said 0 % (a statement stood behind a `#`).
- **Measured** (charger, recorded thumbs `walk/round_1359` replayed, 3 x 20 s, after the first 3 s): repeats per 10 s player 1 2-39 -> 0-1, player 2 13-29 -> 1-2; touch to picture 33 ms as before. Four: 60 for all after the start, 1-4 repeats each in about 15 s. Speed flips at walls about the same number (thumb wobbles at walls), of the single stops only turning round is left.
- The turning is uneven by about 1 px; the recorder now has the phone's own time (`ts`), so a new recording tells finger from Wi-Fi.
- Tests: `walk/wall.gd` (headless: walls, corner, slope, guest), `walk/phones_replay.gd` (P=). NOT yet tried with real phones.
- **THE zoom the user kept seeing (standing -> walking), fixed:** `room_sight.gd` sets `cam.cull_mask` right before drawing whenever the eye has moved 0.1 m; Godot then resets the camera's lens, so tall.gd's widened one was lost: single pictures 1.7x too large. Now `_look()` calls `Settings.tall.lens()` again. Real pictures while walking: 7 jumps in 60 -> 0. The recorder never showed it: it wrote `cam.fov`, not the lens drawn with.
