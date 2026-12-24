# Recorded nights: feedback/nights/<YYYY-MM-DD_HH-MM-SS>_<player>.json
Written by scripts/party/night_log.gd (every 10 s, at the end, on quitting), read in the chat to balance the game. Stays on this Mac.
```
{"version": 2, "player": "Nico", "started": "2026-12-23 18:40:12", "difficulty": 1,
 "constants": {"SCALE": 0.052, "RISE": 0.6, ...},          every constant of the formula block in party.gd
 "columns": ["t", "fun", "rate", "music", "dead", "tasks", "leak", "vol_attic", "vol_room5", "aura", "drunk", "danger", "stress", "open", "slow", "speed", "room", "heads", "full", "frame"],
 "seconds": [[...], ...],                                   one row per second of play, same order as columns
 "events": [{"t": 63.2, "kind": "...", "what": "...", ...}, ...],
 "end": null | {"t": 512.0, "why": "fun" | "police" | "sober" | "ambulance" | "survived" | "quit", "fun": 0.0}}
```
- `rate`: fun per MINUTE of the formula (fun_rate().rate * 60), `leak` also per minute. `music`, `dead`, `tasks`: in normal open tasks. `slow` 0/1. `speed` m/s the player walks.
- events: `event` (what = name in party.gd EVENTS, or "bar"; `fun` = fun it really moved, `aura` = aura it moved if any) · `job_start` (what = job id) ·
  `job_done` / `job_failed` (what, `age` s open, `by` = "player" or a flatmate) · `game_start` / `game_end` (what = minigame id, end: `ok`, `secs`, `fun` = fun moved in it by play_fun) ·
  `volume` (what = "attic" / "room5", `from`, `to`: the player turned the knob) · `send` (what = job id, `by` = flatmate) · `send_over` (what = job id: the flatmate gave up, botched it or it was taken off them; from round 38 on).
- Not recorded: the tutorial, test runs without a window (unless `-- --night-log=<folder>`), nights under 30 s.
- Version 2 (round 36): `heads` guests staying (without flatmates, DJs, table players and those on their way out), `full` = what fun gains count in the emptying house (0.4..1).
  `game_start` has `challenged: true` when a guest asked for the game (else beer pong / rage cage give half the fun). Talks with the police are `police_talk`; their `ok` says nothing, see event `police_left`.
- BABY ends at 600 s, NORMAL at 840 s (600 before round 39) with "survived"; PRO is endless.
