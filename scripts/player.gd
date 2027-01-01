# First-person controller. WASD move, Shift run, Space jump, mouse look,
# Drinks go in the right hand, a cigarette in the left (both at once is fine).
# Both mouse buttons interact (right click drinks when nothing usable is aimed at); E is the inventory (inventory.gd).
# C drinks (or smokes, without a drink), V smokes, P puts the drink down, then the cigarette.
# Drunk, the walk carries momentum and fast mouse turns drag and overshoot (constants below).
# Esc opens the pause menu (pause_menu.gd; give up = main menu), N toggles noclip fly (only when started with `-- --noclip`).
extends CharacterBody3D

signal acted(kind: String)   # a one-shot everybody can see begins: sip, puff, shot, knock, cup, throw, press (co-op: Net)

const SmokePuff = preload("res://scripts/character/smoke.gd")
const Character = preload("res://scripts/character/character.gd")
const HELD_SHADER = preload("res://shaders/psx_held.gdshader")
const WORLD_SHADER = preload("res://shaders/psx.gdshader")
const Rooms = preload("res://scripts/rooms.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Zone = preload("res://scripts/games/zone.gd")
const PauseMenu = preload("res://scripts/pause_menu.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Sfx = preload("res://scripts/sfx.gd")
const VIEW_SHADER = preload("res://shaders/psx_viewmodel.gdshader")
const Templates = preload("res://scripts/character/templates.gd")
const Grips = preload("res://scripts/carry_grips.gd")
const ARM_SKIN := Color(0.93, 0.72, 0.58)   # the skin the arm tints below were made for
const ARM_SCALE := 1.3
const EYE := Vector3(0, 1.6, 0)

const WALK := 3.2
const RUN := 6.0
const CARRY := 0.6           # ... times this with a crate in both hands (a receiver: normal walk, no sprint)
const LEAN := 0.55           # ... with somebody hanging on the shoulder
const JUMP := 4.0
const SENS := 0.0025
const GRAVITY := 9.81
const DOUBLE_TAP := 0.3
const FOV_BASE := 70.0
const FOV_SPRINT := 78.0

# ---------- drunk momentum (all scaled by drunk_w(): 0 sober, ~0.23 at 50 drunk, 1 at 100) ----------
const MOM_CURVE := 1.5       # drunk_k() ^ this: higher = light tipsiness is felt even less
const THUMB := 35.0           # m/s2, split screen: walking after 0.09 s, running after 0.17 s, the same to stop
const RUN_IN := 0.25           # s of running before the arms run, too (split screen)
const RUN_OUT := 0.6           # s without before they stop (recorded: a thumb pauses 0.43 s at most)
const RUN_FADE := 0.4          # s from one to the other
const TAU_GO := 0.25         # s time constant to get going / curve into a new direction, fully drunk
const TAU_STOP := 0.3        # s time constant to stop or reverse, fully drunk (overrun = speed x this)
const TAU_SPRINT := 1.15     # TAU_STOP multiplier while still faster than a walk
const STUMBLE_FROM := 0.45   # drunk_w() needed to stumble (about 67 drunk)
const STUMBLE_SPEED := 2.4   # m/s needed when stopping / reversing to stumble
const STUMBLE_CHANCE := 0.35 # chance per hard stop, fully drunk
const STUMBLE_EVERY := 6.0   # s at least between stumbles
const STUMBLE_PUSH := 1.1    # m/s extra step sideways / forward
const STUMBLE_DIP := 0.09    # m the camera dips
const STUMBLE_T := 0.45      # s the dip lasts
const LAG_STAND := 0.85      # share of a fast mouse turn that drags behind, standing, fully drunk
const LAG_WALK := 0.5        # the same while walking
const LAG_PITCH := 0.25      # up / down gets this fraction of the yaw lag
const TURN_CAREFUL := 1.0    # rad/s: mouse slower than this is never lagged
const TURN_FAST := 5.0       # rad/s: mouse faster than this is lagged fully
const TURN_WINDOW := 0.1     # s over which the mouse speed is measured
const VIEW_OMEGA := 9.0      # rad/s stiffness of the lagging view (higher = catches up sooner)
const VIEW_DAMP := 0.6       # damping of the lagging view (lower = more overshoot, 1 = none)

var cam: Camera3D
var col: CollisionShape3D
var noclip := false
var sprinting := false
var _run_k := 0.0              # see _think_run()
var _run_look := false
var _run_t := 0.0
var w_down := false
var tap_sprint := false
var last_w_release := -10.0
var arms: Node3D
var swing_k := 0.0
var arm_l: Node3D
var arm_r: Node3D
var skin_mats: Array[ShaderMaterial] = []   # of both arms; party/aura_fx.gd hangs its glow on them
var ph_skin: ShaderMaterial                  # ... and of the phone hand, which is a picture of its own
var bob := 0.0
var sway := Vector2.ZERO
const REACH := 2.5
const AIM_RINGS := [1.2, 2.6]   # degrees beside the crosshair a click still counts (2.6 = 8 pixels)
const AIM_GRACE := 250          # ms a target still counts after the crosshair has left it
var _last_aim: Node
var _last_aim_at := 0
var press_t := 1.0 # 0..1 right-hand press animation (1 = idle)
var flinch := 0.0 # 1 -> 0 arm flinch
var shake := 0.0 # seconds of camera shake left
var kb := Vector3.ZERO
var idle_t := 0.0
var _nerves := 0.0   # smoothed stress for the tremble
var keys := {}   # "kitchen" -> true once picked up
var _jump_lock := false
var frozen := false:   # overlay minigame (Jobs.play): no move, look or interact
	set(v):
		frozen = v
		if v:
			_holding = ""
var talk_to: Node3D = null   # hold_talk(): in a conversation with them
var pinned := false   # tied to a spot (shot shift): no walking, jumping or being pushed; look and click work
var held: Node3D = null   # carried item (hold / take), hangs under the camera
var cig: Node3D = null    # cigarette in the left hand, independent of `held` (gone when both hands carry something)
var key_prop: Node3D = null   # the kitchen key in the left hand while `keys` has it (hidden: see key_hidden)
const TOUCH := 0.6        # people nearer than this slow you to SQUEEZE while you slide around them
const SQUEEZE := 1.3
# split screen (_squeeze()): a brake that snaps on and off looks like a dropped picture
const GUEST_NEAR := 0.35      # m more room at a run: braking begins earlier, as it takes longer
const GUEST_FACE := 0.5        # heading so directly into them (0..1) brakes fully, past them hardly
const GUEST_IN := 0.1          # s to brake
const GUEST_OUT := 0.25        # s to let go
const GUEST_PUSH := 0.06       # s time constant of the sideways push
var _brake := 0.0
var _shove := Vector3.ZERO
const HOLD_AT := Vector3(0.24, -0.3, -0.6)

# held things: "" = empty hands, "free" = plain hold(), "one" = beer / long in the right hand, "two" = both hands,
# "bag" = a trash bag hanging from the right hand
const SIPS := 6
# two-handed: the hands reach for the thing where it stands, close, then lift it; putting down is the way back
const TWO_REACH := 0.34
const TWO_CLOSE := 0.16
const TWO_LIFT := 0.5
const RIMS := {"crate_beer": Vector2(0.24, 0.2), "crate_long": Vector2(0.194, 0.09)}   # open crates: middle of the side wall, its height
# one-hand grips: hand-local point (arm units) and the item's basis in the hand
const HoldKey := preload("res://scripts/hold/key.gd")
const HoldBag := preload("res://scripts/hold/bag.gd")
const BagEmpty := preload("res://scripts/hold/bag_empty.gd")
const BagFull := preload("res://scripts/hold/bag_full.gd")
const GRIP_GLASS := Vector3(0.0, -0.045, -0.088)
const GRIP_CIG := Vector3(-0.018, 0.0, -0.135)
# The cigarette in your own hand: held near the mouth end (-0.0425), so that the paper shows past the fingers, and burnt down
# further than the others see it (character.gd burn), or the fingers would hide how much is gone.
const CIG_GRIP := -0.03
const CIG_STUB := -0.004
static var BASIS_GLASS := Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1))   # item up = thumb side
static var BASIS_CIG := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))     # item +z = out of the back of the hand
static var BELOW := _xf(Vector3(-0.28, -0.7, -0.38), 17, -13, 52)   # left hand out of sight below the view
# Sip and puff, held on: s until the first swallow / drag counts, between two counts, and to take the hand down after the last.
const FIRST := {"sip": 0.9, "puff": 1.15}
const SWALLOW := 0.95
const DRAG := 0.7            # the ember glows and the paper burns this long before a drag counts
const AWAY := 0.8            # ... and between two the cigarette goes a little away
const LOWER := 0.45
const ACT_T := {"cup": 1.35, "throw": 0.6, "shot": 1.7, "knock": 1.1}
var _mode := ""
var _swapped: Array = []       # [mesh, material_override, surface overrides, cast_shadow] to restore
var _held_mats := {}           # world material -> held version
var _glass_shader: Shader
var _bbox := AABB()             # held item's mesh bounds, item space
var _pick_t := 0.0
var _pick_from := Transform3D.IDENTITY   # where it stood, world space (frame of _two)
var _pick_seen := false        # ... false: it was nowhere, it comes up from below the view
var _two := Transform3D.IDENTITY   # frame of the two-handed item: origin its floor centre, x to the right hand (arms space)
var _two_yaw := 0.0            # the item's turn inside that frame (long side across, front or back to the player)
var _two_rim := Vector2.ZERO   # RIMS entry, zero = closed box, held under its lower edge
var _two_box := AABB()
var _two_kind := "crate"         # "crate" (open, has a rim) / "receiver" (closed box) ...
var _two_bare := false          # furniture (acts 1 and 3): the hands stay below the view
var _two_size := {}              # ... and the measures carry_grips.gd works with
var _two_open := 0.0           # 1 = hands beside it and open, 0 = closed round it
var _wrist := 0.0              # 1 = the forearms point to the elbows, 0 = straight behind the hands
var _lag := Vector3.ZERO       # the weight in both hands trails behind the view
var _lag_v := Vector3.ZERO
var _lag_cam := Transform3D.IDENTITY
var _ghost: Node3D = null      # picture of a thing just taken from both hands, on its way down
var _ghost_t := 0.0
var _ghost_from := Transform3D.IDENTITY
var _ghost_to := Transform3D.IDENTITY   # world space
var _ghost_real: Node3D = null # ... the thing itself, hidden until the picture is there
var _shown: Array = [Transform3D.IDENTITY, Transform3D.IDENTITY]   # arm poses (unscaled), left / right
var _from: Array = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _blend := 1.0
var _blend_t := 0.35
var _act := ""
var _act_t := 0.0
var _holding := ""             # what keeps the sip / puff going: "sip" / "smoke" (keys), "left" / "right" (mouse); "" = nothing
var _gulp_at := INF            # _act_t at which the running swallow / drag counts
var _end_at := 0.0             # _act_t at which the sip / puff is over
var _gulps := 0                # counted in this one
var _gulp_t := -INF            # when the last one counted, held on
var _smoke_at := INF
var _cup: Node3D = null
var _cup_next := false
# table tennis at a table game (hold_ball): the ball sits in the right hand, between thumb and index / middle finger
const BALL_GRIP := Vector3(-0.028, -0.048, -0.132)   # hand-local, arm units
const RELEASE_T := 0.27        # s into the throw when the ball leaves the fingers
var ball_wanted := false       # set by the table minigame: there is a ball to hold now
var _ball: Node3D = null
var _ball_k := 0.0             # 0 empty hand resting .. 1 holding; 0.5 = below the view, fetching / putting away
var _on_release := Callable()
# beer pong trick shots (pong_game.gd): s of the arm animation, s until the ball leaves, s of camera movement
const TRICKS := {"fade": {"act": 1.1, "rel": 0.55, "cam": 1.3}, "lob": {"act": 1.15, "rel": 0.6, "cam": 1.75}}
var trick_next := ""           # set before throw_anim: this throw is a trick shot
var _trick := ""
var _trick_t := 0.0
var _trick_tilt := 0.0         # camera pitch the trick has added (taken off again)
var _trick_back := 0.0         # m the fadeaway may hop back before a wall
var _ease := Vector3.ZERO      # camera ease after sit() / stand()
var _fov := FOV_BASE           # without the drunk widening
var _drunk_t := 0.0
var _look_from := Vector2.ZERO  # look_at_point: (yaw, pitch)
var _look_to := Vector2.ZERO
var _look_t := 1.0
var _look_secs := 0.4
var _phone := false
var _phone_k := 0.0            # 0 put away .. 1 up: the panel (phone.gd) takes over from the 3D phone
var _phone_t := 0.0            # s with the phone up (drunk drift)
var _tap_t := 1.0              # 0..1 thumb taps (1 = resting)
var _taps := 1
var key_away := false          # the kitchen key is in the pocket (jobs/inventory.gd)
var _hold_key := HoldKey.new()
var _hold_bag: HoldBag = BagEmpty.new()
var _left_away := false        # the left arm waits below the view while the phone hand is up
var _ph: Node3D                # the hand holding the phone: a picture of its own, see _build_phone_hand()
var _ph_body: Node3D
var _ph_thumb: Node3D
var _ph_views: Array[SubViewport] = []   # behind / in front of the panel
var _ph_cams: Array[Camera3D] = []
var _sprint_t := 0.0           # s the current sprint has been running
var _sprints := 0              # sprints since the last panting
var _huss_at := randi_range(4, 6)
var _huss: AudioStreamPlayer
var _hurt_ms := -10000
var _arms_shown := true
var _soft := Vector2.ZERO       # see _soften()
var _wall := Vector2.ZERO       # the wall touched in the last step points this way
var _mom := Vector2.ZERO        # walking velocity (x, z) carried over while drunk
var _want := Vector2.ZERO       # last tick's wanted velocity (to notice a hard stop)
var _pend := Vector2.ZERO       # (yaw, pitch) the view still has to turn
var _spin := Vector2.ZERO       # speed of that catching up
var _mouse_turn := 0.0          # recent mouse yaw, rad
var _view := Vector2.ZERO       # (yaw, pitch) as last written here; anything else was set from outside
var _last_pos := Vector3.ZERO   # to notice teleports
var leaning: Node3D = null      # see lean_on()
var lean_lock := false          # pulling them up / setting them down: no walking, the steps to lean_to come by themselves
var lean_to := Vector3.INF
var lean_off := Callable()      # a click on nothing: let them lie down
var _lean_w := 0.0
var _lean_cam := [0.0, 0.0, 0.0, 0.0]   # what the weight does to the view: aside, down, roll, turn
var _lean_far: Array[MeshInstance3D] = []   # the right arm while it goes round their back: drawn in the world, behind them
var _stumble_t := 1.0           # 0..1 camera dip (1 = none)
var _stumble_wait := 0.0

func _ready() -> void:
	add_to_group("player")
	collision_layer = 1 << 13   # own layer: people do not collide with the player either
	collision_mask |= 1 << 11   # open door leaves (door.gd)
	col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	add_child(col)
	cam = Camera3D.new()
	cam.position.y = 1.6
	cam.fov = 70.0
	cam.near = 0.05
	add_child(cam)
	Net.register(self)
	if not Net.running:   # (co-op: chosen in the lobby)
		Templates.new_avatar()   # this round's look; before the arms, which take its skin
	_build_arms()
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	if Settings.pane:   # else a step that touches two walls (corner, door frame) is called off as a whole: with a soft start that is stop and go
		floor_block_on_wall = false
	if ResourceLoader.exists("res://scripts/highlight.gd"):   # lights up what the crosshair is on
		var hl: Node = load("res://scripts/highlight.gd").new()
		add_child(hl)
		hl.setup(self)
	Settings.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(e: InputEvent) -> void:
	if frozen:
		return
	if e is InputEventMouseMotion and Settings.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(-e.relative * SENS * Settings.sensitivity)
		sway += e.relative * 0.0004
	elif e is InputEventMouseButton and e.pressed:
		if Settings.mouse_mode != Input.MOUSE_MODE_CAPTURED:   # before _interact(): it may open something with a cursor
			Settings.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if e.button_index == MOUSE_BUTTON_LEFT:
			if tap_consumes():
				var n := aimed()
				_sip()
				if n == null or not str(n.get("hint")).ends_with("(hold click)"):   # that hold is the job's
					_hold_on("left")
			else:
				_interact()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if aimed(true) != null:
				_interact()
			else:
				_sip()
				_hold_on("right")
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			if Settings.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				pause()
		elif Settings.hit(e, "sip") and Settings.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_sip()
			_hold_on("sip")
		elif Settings.hit(e, "smoke") and Settings.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_puff()
			hold_smoke()
		elif Settings.hit(e, "drop") and Settings.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_put_down()
		elif e.keycode == KEY_N and OS.get_cmdline_user_args().has("--noclip"):
			noclip = not noclip
			col.disabled = noclip
			velocity = Vector3.ZERO
			_calm()

# ---------- pause ----------

# The Esc menu in the world. Not while somebody else has the input (frozen: minigames, police, blackout, ending).
func pause() -> void:
	if frozen or _menu_open("phone") or _menu_open("inventory"):
		return
	var party := get_tree().get_first_node_in_group("party")
	if party != null and party.stage in ["intro", "ending"]:
		return
	PauseMenu.open(get_tree(), _give_up)

# The night ends; the tutorial handles its own way out.
func _give_up() -> void:
	Engine.time_scale = 1.0
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	if tutorial != null and tutorial.has_method("on_give_up"):
		tutorial.on_give_up()
		return
	Settings.practice = false
	Net.leave()
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

# ---------- drunk momentum ----------

func drunk_w() -> float:
	return pow(drunk_k(), MOM_CURVE)

# Nothing carries over.
func _calm() -> void:
	_mom = Vector2.ZERO
	_soft = Vector2.ZERO
	_want = Vector2.ZERO
	_stumble_t = 1.0
	_calm_view()

func _calm_view() -> void:
	_pend = Vector2.ZERO
	_spin = Vector2.ZERO
	_mouse_turn = 0.0

# Walking about normally (not held, seated, turned by someone or knocked).
func _free() -> bool:
	return not (frozen or pinned or talk_to != null or _sitting or noclip or _look_t < 1.0 or kb.length_squared() > 0.04)

# The view was turned by someone else: forget what was still to come.
func _check_view() -> void:
	if absf(angle_difference(_view.x, rotation.y)) > 0.001 or absf(_view.y - cam.rotation.x) > 0.001:
		_calm_view()
		_view = Vector2(rotation.y, cam.rotation.x)

# Mouse turn d = (yaw, pitch) in rad. Sober or careful: all at once. Drunk and fast: part of it drags behind.
func _look(d: Vector2) -> void:
	_check_view()
	_mouse_turn += absf(d.x)
	var lag := 0.0
	var w := drunk_w()
	if w > 0.0 and _free() and not _menu_open("phone") and not _menu_open("inventory"):
		var walking := clampf(Vector2(velocity.x, velocity.z).length() / WALK, 0.0, 1.0)
		lag = w * lerpf(LAG_STAND, LAG_WALK, walking) * smoothstep(TURN_CAREFUL, TURN_FAST, _mouse_turn / TURN_WINDOW)
	rotate_y(d.x * (1.0 - lag))
	cam.rotation.x = clampf(cam.rotation.x + d.y * (1.0 - lag * LAG_PITCH), -1.5, 1.5)
	_pend.x += d.x * lag
	_pend.y = clampf(cam.rotation.x + _pend.y + d.y * lag * LAG_PITCH, -1.5, 1.5) - cam.rotation.x
	_view = Vector2(rotation.y, cam.rotation.x)

# The lagging part catches up on a slightly underdamped spring, so it overshoots a little and settles.
func _settle_view(dt: float) -> void:
	_check_view()
	_mouse_turn *= exp(-dt / TURN_WINDOW)
	if not _free() or _menu_open("phone") or _menu_open("inventory"):
		_calm_view()
		return
	if _pend == Vector2.ZERO and _spin == Vector2.ZERO:
		return
	_spin += (_pend * VIEW_OMEGA * VIEW_OMEGA - _spin * 2.0 * VIEW_DAMP * VIEW_OMEGA) * dt
	var step := _spin * dt
	if _pend.length() < 0.002 and _spin.length() < 0.02:
		step = _pend
		_spin = Vector2.ZERO
	_pend -= step
	rotate_y(step.x)
	cam.rotation.x = clampf(cam.rotation.x + step.y, -1.5, 1.5)
	_view = Vector2(rotation.y, cam.rotation.x)

# Split screen: a thumb goes from standing to running and back in a blink, the view lurched. Softened is what the player wants, in
# their own directions (turning is not delayed). A wall takes the part into it; that part comes back by itself, or getting going
# along the wall would take 0.4 s, and slipping off its end would be a jump.
func _soften(want: Vector2, dt: float) -> Vector2:
	if not Settings.pane:
		return want
	var to := want.rotated(rotation.y)
	if not _free() or lean_lock or drunk_w() >= STUMBLE_FROM:   # (very drunk: _momentum() is softer still)
		_soft = to
	else:
		var d := to - _soft
		var into := d.project(_wall.rotated(rotation.y)) if _wall != Vector2.ZERO else Vector2.ZERO
		_soft += (d - into).limit_length(THUMB * dt) + into.limit_length(THUMB * dt)
	return _soft.rotated(-rotation.y)

# Wanted walking velocity -> the one actually walked. Sober (or not free): the same.
func _momentum(want: Vector2, dt: float) -> Vector2:
	var w := drunk_w()
	_stumble_wait -= dt
	if w <= 0.0 or not _free():
		_mom = want
	else:
		var stopped := want == Vector2.ZERO and _want != Vector2.ZERO
		var reversed := want.dot(_mom) < 0.0 and _want.dot(_mom) >= 0.0
		if (stopped or reversed) and w >= STUMBLE_FROM and _mom.length() >= STUMBLE_SPEED \
				and _stumble_wait <= 0.0 and is_on_floor() and randf() < STUMBLE_CHANCE * w:
			var fwd := _mom.normalized()
			_mom += (fwd * 0.6 + fwd.orthogonal() * (0.8 if randf() < 0.5 else -0.8)) * STUMBLE_PUSH
			_stumble_t = 0.0
			_stumble_wait = STUMBLE_EVERY
		var braking := want.length() < _mom.length() * 0.95 or want.dot(_mom) < 0.0
		var tau := (TAU_STOP if braking else TAU_GO) * w
		if braking and _mom.length() > WALK * 1.1:
			tau *= TAU_SPRINT
		_mom = _mom.lerp(want, 1.0 - exp(-dt / tau))
		if want == Vector2.ZERO and _mom.length() < 0.05:
			_mom = Vector2.ZERO
	_want = want
	return _mom

func _physics_process(dt: float) -> void:
	var inp := Vector2(
		float(Settings.down("right")) - float(Settings.down("left")),
		float(Settings.down("back")) - float(Settings.down("forward")))
	if Settings.stick != Vector2.ZERO:
		inp = Settings.stick
	if global_position.distance_squared_to(_last_pos) > 0.0004 and not has_meta("led"):   # teleported
		_calm()
	_last_pos = global_position
	if frozen:
		inp = Vector2.ZERO
		_jump_lock = true   # jump is a minigame button: it must be let go before it jumps again
	elif not Settings.down("jump"):
		_jump_lock = false
	var texting := _menu_open("phone")   # walks on, at a walk
	if texting and ["forward", "back", "left", "right"].any(func(act: String) -> bool:   # walking on the arrow keys: they choose on the phone
			return Settings.code(act) in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT] and Settings.down(act)):
		inp = Vector2.ZERO
	if talk_to != null and not is_instance_valid(talk_to):
		talk_to = null
	if _menu_open("inventory") or pinned or talk_to != null:   # W / S and the arrows choose in the inventory
		inp = Vector2.ZERO
		_jump_lock = true
	_update_sprint(inp)
	if texting or _menu_open("inventory") or pinned or leaning != null:
		sprinting = false
	_pant(dt)
	var spd := (RUN if sprinting else WALK) * (CARRY if _mode == "two" and not get_meta("no_sprint", false) else 1.0) * (LEAN if leaning != null else 1.0)
	if leaning != null and not is_instance_valid(leaning):
		leaning = null
	_think_run(dt)
	if not Settings.pane:   # split screen: no zoom at all for running, tried with a cooldown, too: still felt like stutter
		_fov = lerpf(_fov, FOV_SPRINT if sprinting else FOV_BASE, 1.0 - exp(-10.0 * dt))
	_turn(dt)
	_settle_view(dt)
	var drunk := drunk_k()
	_drunk_t += dt
	# drunk: wider and breathing view (+18 at most), a slow roll and look-around that the mouse can always correct
	cam.fov = _fov + drunk * (15.0 + 3.0 * sin(_drunk_t * 1.1))
	cam.rotation.z = drunk * 0.06 * sin(_drunk_t * 0.73)
	cam.rotation.y = drunk * 0.025 * sin(_drunk_t * 0.51 + 1.0)
	_lean_w = move_toward(_lean_w, 1.0 if _leads() else 0.0, dt / 0.35)
	_animate_arms(dt, Vector2(velocity.x, velocity.z).length() if not noclip and is_on_floor() else 0.0)
	_ease = _ease.lerp(Vector3.ZERO, 1.0 - exp(-10.0 * dt))
	cam.position = EYE + _ease
	_stumble_t = minf(_stumble_t + dt / STUMBLE_T, 1.0)
	cam.position.y -= STUMBLE_DIP * sin(PI * _stumble_t)
	_trick_cam(dt)
	_lean_view(dt)
	if _sitting:   # at a game table: stays on the seat, nobody can push the view off it
		velocity = Vector3.ZERO
		_calm()
		return
	if has_meta("led"):   # at the other end of a piece of furniture (acts/pair_carry.gd moves them); looking about works
		kb = Vector3.ZERO
		velocity = Vector3.ZERO
		_last_pos = global_position
		return
	if pinned or talk_to != null:   # held on the spot: only gravity
		kb = Vector3.ZERO
		_calm()
		velocity = Vector3(0, 0.0 if is_on_floor() else velocity.y - GRAVITY * dt, 0)
		if not noclip:
			move_and_slide()
		_last_pos = global_position
		return
	if noclip:
		_calm()
		var d := cam.global_basis * Vector3(inp.x, 0.0, inp.y)
		if d.length() > 0.0:
			global_position += d.normalized() * spd * 2.0 * dt
		_last_pos = global_position
		return
	var dir := transform.basis * Vector3(inp.x, 0.0, inp.y)
	dir.y = 0.0
	dir = dir.normalized()
	kb = kb.lerp(Vector3.ZERO, 1.0 - exp(-5.0 * dt))
	var crowd := get_tree().get_first_node_in_group("crowd")   # a packed crowd slows you down
	if crowd != null:
		spd *= crowd.slow_factor()
	spd *= float(get_meta("pace", 1.0))   # a heavy piece of furniture (acts/pair_carry.gd)
	if dir != Vector3.ZERO:   # drunk, or with somebody hanging on: the walk drifts from side to side
		dir += global_basis.x * (maxf(drunk, 0.6 if leaning != null else 0.0) * 0.28 * sin(_drunk_t * 1.4))
	if leaning != null and leaning.has_method("stumbling"):   # both sway: a step to their side, hardly forward
		var st: float = leaning.stumbling()
		spd *= 1.0 - 0.6 * st
		if dir != Vector3.ZERO:
			dir += global_basis.x * 0.5 * st
	if lean_lock and leaning != null:
		dir = Vector3(lean_to.x - global_position.x, 0, lean_to.z - global_position.z) if lean_to != Vector3.INF else Vector3.ZERO
		spd = minf(dir.length() * 7.0, 2.2) if dir.length() > 0.03 else 0.0
		dir = dir.normalized()
	var walk := _momentum(_soften(Vector2(dir.x, dir.z) * spd, dt), dt)
	var v := _squeeze(Vector3(walk.x, 0.0, walk.y), dt)
	velocity.x = v.x + kb.x
	velocity.z = v.z + kb.z
	if is_on_floor():
		if Settings.down("jump") and not frozen and not _jump_lock and _mode != "two" and leaning == null:   # no jumping with a crate or a drunk
			velocity.y = JUMP
	else:
		velocity.y -= GRAVITY * dt
	move_and_slide()
	_last_pos = global_position
	_wall = Vector2.ZERO
	for i in get_slide_collision_count():   # walls eat the momentum
		var n := get_slide_collision(i).get_normal()
		if absf(n.y) < 0.6:
			var flat := Vector2(n.x, n.z).normalized()
			_mom -= flat * minf(_mom.dot(flat), 0.0)
			_wall = flat
			var side := flat.rotated(rotation.y)
			_soft -= side * minf(_soft.dot(side), 0.0)

# The jobs module `module` ("phone", "inventory") is up.
func _menu_open(module: String) -> bool:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var node: Node = jobs.get_node_or_null(module) if jobs != null else null
	return node != null and node.get("open") == true

# People do not block the player: touching one slows the walk and steers it round them, and guests step aside a little.
func _squeeze(v: Vector3, dt: float) -> Vector3:
	var walk := v.normalized()
	var slow := 0.0
	var push := Vector3.ZERO
	for c: CharacterBody3D in get_tree().get_nodes_in_group("characters"):
		if c == leaning:
			continue
		var away := global_position - c.global_position
		if absf(away.y) > 1.0:
			continue
		away.y = 0.0
		var d := away.length()
		if Settings.pane and walk != Vector3.ZERO:
			var near := TOUCH + GUEST_NEAR * clampf((v.length() - SQUEEZE) / (RUN - SQUEEZE), 0.0, 1.0)
			var face := smoothstep(0.0, GUEST_FACE, -walk.dot(away) / maxf(d, 0.01))
			slow = maxf(slow, clampf((near - d) / (TOUCH / 3.0), 0.0, 1.0) * face)
		if d >= TOUCH:
			continue
		var o := 1.0 - d / TOUCH
		away = away / d if d > 0.01 else global_basis.x
		var p := away * 0.8 * o
		if walk != Vector3.ZERO and walk.dot(away) < 0.0:   # heading into them: sideways only, so it never stops you
			if not Settings.pane:
				slow = maxf(slow, minf(o * 3.0, 1.0))
			var side := away - walk * away.dot(walk)
			if side.length() < 0.1:
				side = walk.cross(Vector3.UP)
			p = side.normalized() * 1.1 * sqrt(o)
		push += p
		if c.is_in_group("guests") and not c.busy() and PhysicsServer3D.body_get_space(c.get_rid()).is_valid():
			c.move_and_collide(-p * 0.6 * dt)
	push = push.limit_length(1.2)
	if Settings.pane:
		_brake = move_toward(_brake, slow, dt / (GUEST_IN if slow > _brake else GUEST_OUT))
		_shove = _shove.lerp(push, 1.0 - exp(-dt / GUEST_PUSH))
		if push == Vector3.ZERO and _shove.length() < 0.02:
			_shove = Vector3.ZERO
		slow = _brake
		push = _shove
	return walk * lerpf(v.length(), minf(v.length(), SQUEEZE), slow) + push

# What a click would use, else null: the thing under the crosshair within 2.5 m (the collider or its nearest ancestor
# with interact()), else the nearest one a few pixels beside it. exact = only right under the crosshair.
func aimed(exact := false) -> Node:
	var fwd := -cam.global_basis.z
	var n := _under(fwd)
	if n == null and not exact:
		for ring: float in AIM_RINGS:
			for k in 8:
				var a := TAU * k / 8.0
				n = _under((fwd + (cam.global_basis.x * cos(a) + cam.global_basis.y * sin(a)) * tan(deg_to_rad(ring))).normalized())
				if n != null:
					break
			if n != null:
				break
	if n != null and not exact:
		_last_aim = n
		_last_aim_at = Time.get_ticks_msec()
	return n

func _under(dir: Vector3) -> Node:
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * REACH)
	q.collide_with_areas = true
	var skip: Array[RID] = [get_rid()]
	if pinned and Net.running:   # side by side behind the bar or at the shot table: the other one is in nobody's way
		for p: Node in Net.players():
			if p != self and p is CollisionObject3D:
				skip.append((p as CollisionObject3D).get_rid())
	q.exclude = skip
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var n := _usable_of(hit)
	for _i in 3:   # people stand round somebody on the floor: past them, but only to help that one up
		if n != null or hit.is_empty() or not (hit["collider"] as Node).is_in_group("characters"):
			break
		skip.append(hit["rid"])
		q.exclude = skip
		hit = get_world_3d().direct_space_state.intersect_ray(q)
		var behind := _usable_of(hit)
		if _wants_hands(behind):
			n = behind
	return n

func _usable_of(hit: Dictionary) -> Node:
	var n: Node = hit.get("collider")
	while n != null and not n.has_method("interact"):
		n = n.get_parent()
	return n

# The view sways and people walk: what was under the crosshair a moment ago still takes the click.
func _interact() -> void:
	var n := aimed()
	if n == null and is_instance_valid(_last_aim) and _last_aim.is_inside_tree() and Time.get_ticks_msec() - _last_aim_at < AIM_GRACE:
		n = _last_aim
	_last_aim = null
	if n != null:
		press_t = 0.0
		acted.emit("press")
		if _wants_hands(n):
			_make_room()
		n.interact()
	elif leaning != null and not lean_lock and lean_off.is_valid():
		lean_off.call()

# Local co-op: the phone has one tap for everything. With a drink or a cigarette in the hand it drinks or smokes, except on somebody who
# takes it ("Give ...", "Clink ..."). An empty bottle, a shot and the drinks of the bar shift are used as ever.
func tap_consumes() -> bool:
	if not Settings.pane or pinned or leaning != null:
		return false
	if held != null and is_instance_valid(held):
		if _mode != "one" or held.has_meta("shift") or str(held.get_meta("item", "")) == "shot" or int(held.get_meta("sips", 0)) <= 0:
			return false
	elif cig == null:
		return false
	var n := aimed()
	var says := str(n.get("hint")) if n != null and n.get("hint") != null else ""
	return not (says.begins_with("Give ") or says.begins_with("Clink ") or _wants_hands(n))

# Somebody lies on the floor: that click needs free hands (jobs/fresh_air_job.gd, party/drunk_fx.gd).
func _wants_hands(n: Node) -> bool:
	var says := str(n.get("hint")) if n != null else ""
	return says == "Help them up" or (says.begins_with("Drag ") and says.ends_with(" out"))

# ... a drink or the like goes into the pocket by itself (no room: put down). Here and not in the job: a friend's pockets are on their computer.
func _make_room() -> void:
	if held == null or not is_instance_valid(held) or _mode == "two" or held.has_meta("shift"):
		return
	var jobs := get_tree().get_first_node_in_group("jobs")
	var inv: Node = jobs.get_node_or_null("inventory") if jobs != null else null
	if inv != null:
		inv.stow("right")

# Local co-op: one thing at a time (drink, cigarette or key). What the hands have goes into the pocket, without room there it is put down.
func _free_hands(cig_too := true) -> void:
	if not Settings.pane:
		return
	var jobs := get_tree().get_first_node_in_group("jobs")
	var inv: Node = jobs.get_node_or_null("inventory") if jobs != null else null
	if _key_out():
		key_away = true
	if inv == null:
		return
	if cig_too and cig != null:
		inv.stow("cig")
	elif not cig_too and held != null and is_instance_valid(held) and _mode != "two":
		inv.stow("right")

# ---------- carrying (jobs) ----------

# Carry n in front of the camera (lower right). Its colliders are switched off until take().
# Items with meta "item" "beer" / "long" are gripped in the right hand instead, "cig" in the left (`at` is ignored).
func hold(n: Node3D, at := HOLD_AT, s := 1.0) -> void:
	var kind: String = n.get_meta("item", "")
	_holding = ""
	if kind == "cig":
		_hold_cig(n)
		return
	if held == null:
		_free_hands()
	if not _carry_start(n):
		return
	if kind in ["beer", "long", "shot"]:
		_mode = "one"
		if not n.has_meta("sips"):
			n.set_meta("sips", SIPS)
		n.transform = Transform3D(Basis(), Vector3(0, -2, 0))   # placed by the hand on the next tick
		_start_blend(0.3)
		_place_item()
	elif kind.begins_with("trash_bag"):
		_mode = "bag"
		n.remove_from_group("trash_bags")
		_hold_bag = BagFull.new() if kind == "trash_bag_full" else BagEmpty.new()
		_hold_bag.dress(n)
		n.transform = Transform3D(Basis(), Vector3(0, -2, 0))
		_start_blend(0.3)
		_place_item()
	else:
		_mode = "free"
		n.transform = Transform3D(Basis().scaled(Vector3.ONE * s), at)

func can_smoke() -> bool:   # a hand free for a cigarette
	return cig == null and _mode != "two" and not _key_out()

func no_smoke_why() -> String:
	return "The key is in your left hand" if _key_out() else "Your left hand is full"

func _key_out() -> bool:   # the key is in the left hand
	return keys.has("kitchen") and not key_away

# The player has the key but it cannot be seen: pocket, both hands carry something, or the phone is up (hud.gd shows an icon then).
func key_hidden() -> bool:
	return key_away or _left_away or _mode == "two" or _ghost != null

# Taking the key drops a lit cigarette.
func _sync_key() -> void:
	if key_prop == null:
		if Settings.pane and (cig != null or held != null):   # one thing at a time: into the pocket with it
			key_away = true
			return
		_drop_cig()
		key_prop = _hold_key.make()
		cam.add_child(key_prop)
		_to_held(key_prop, [])
		key_prop.position = Vector3(0, -2, 0)
	else:
		key_prop.queue_free()
		key_prop = null
	_start_blend(0.35)
	_place_item()

func _hold_cig(n: Node3D) -> void:
	if not can_smoke():
		n.queue_free()
		return
	_free_hands(false)
	cig = n
	if not n.has_meta("sips"):
		n.set_meta("sips", SIPS)
	cam.add_child(n)
	_to_held(n, [])
	var paper := (n.get_child(0) as MeshInstance3D).get_active_material(0) as ShaderMaterial
	if paper != null:   # in the hallways only the blue ambient light reached it (grey), as with the arms
		paper.set_shader_parameter("glow", 0.4)
	n.position = Vector3(0, -2, 0)
	_start_blend(0.3)
	_place_item()

# `keep`: hand the cigarette back (out of the tree, for the pockets) instead of throwing it away.
func _drop_cig(keep := false) -> Node3D:
	if cig == null:
		return null
	var n := cig
	cig = null
	_holding = ""
	if keep:
		cam.remove_child(n)
	else:
		n.queue_free()
	if _act == "puff":
		_act = ""
	_start_blend(0.35)
	return n if keep else null

# Detaches n from the world and hangs it under the camera, with held materials.
func _carry_start(n: Node3D) -> bool:
	if held != null and is_instance_valid(held):
		return false
	held = n
	set_meta("no_sprint", false)
	if n.get_parent() != null:
		n.get_parent().remove_child(n)
	cam.add_child(n)
	_collide(n, false)
	_bbox = _bounds(n)
	_to_held(n, _swapped)
	return true

# Hands the carried item back (detached, colliders on, unscaled), or null.
func take() -> Node3D:
	var n := held
	var was := _mode
	_holding = ""
	held = null
	_mode = ""
	set_meta("no_sprint", false)
	if _act == "sip":
		_act = ""
	if was in ["two", "one", "bag"]:
		_start_blend(0.4)
	if was == "bag" and n != null and is_instance_valid(n):
		_hold_bag.undress()
	if was == "two":
		_ghost_start(n)
	if n == null or not is_instance_valid(n):
		_swapped.clear()
		return null
	_restore(_swapped)
	n.visible = _ghost == null
	cam.remove_child(n)
	n.transform = Transform3D.IDENTITY
	_collide(n, true)
	return n

# Two-handed carry in front of the body (receiver, crate): both hands grip the sides and lift it.
# take() works as for hold(). no_sprint: walking only.
func hold_two_handed(n: Node3D, no_sprint := false) -> void:
	var from := Transform3D.IDENTITY
	var was_in_world := n.is_inside_tree()
	if was_in_world:
		from = n.global_transform.orthonormalized()
	if not _carry_start(n):
		return
	_free_hands()
	_drop_cig()   # both hands are needed
	set_meta("no_sprint", no_sprint)
	_mode = "two"
	_two_bare = n.has_meta("no_hands")
	_pick_t = 0.0
	_start_blend(TWO_REACH)
	_two_box = _bbox
	_two_rim = RIMS.get(n.get_meta("item", ""), Vector2.ZERO)
	_two_yaw = PI * 0.5 if _bbox.size.z > _bbox.size.x * 1.1 else 0.0
	_two_kind = "receiver" if _two_rim == Vector2.ZERO else "crate"
	var turned := absf(sin(_two_yaw)) > 0.5
	var wide := _bbox.size.z if turned else _bbox.size.x
	_two_size = {"w": wide, "d": _bbox.size.x if turned else _bbox.size.z, "h": _bbox.size.y,
		"rx": _two_rim.x, "ry": _two_rim.y}
	_two_open = 1.0
	_pick_seen = was_in_world
	if was_in_world:
		if (from.basis * Basis(Vector3.UP, -_two_yaw)).x.dot(global_basis.x) < 0.0:   # from behind: it is not turned round
			_two_yaw += PI
		_pick_from = from * Transform3D(Basis(Vector3.UP, -_two_yaw), Vector3.ZERO)
	else:   # new from a shelf: it stands where the player is looking
		var at := _aim_point()
		if at != Vector3.INF:
			_pick_seen = true
			_pick_from = Transform3D(global_basis.orthonormalized(), at - Vector3(0, _bbox.size.y * 0.5, 0))
	_place_two()

# Where the thing the player is aiming at is hit, INF = nothing to use there.
func _aim_point() -> Vector3:
	if not is_inside_tree() or aimed() == null:
		return Vector3.INF
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * REACH)
	q.collide_with_areas = true
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).get("position", Vector3.INF)

# Table games: stand at floor point `at` looking at `look` (camera pitched down to it); stand() goes back.
var _stand_xf := Transform3D.IDENTITY
var _stand_cam := Vector3.ZERO
var _sitting := false
func sit(at: Vector3, look: Vector3) -> void:
	var eye := cam.global_position
	if not _sitting:
		_stand_xf = global_transform
		_stand_cam = cam.rotation
		_sitting = true
	velocity = Vector3.ZERO
	_calm()
	global_position = at + Vector3(0, 0.02, 0)
	var d := look - at
	rotation.y = atan2(-d.x, -d.z)
	cam.rotation = Vector3(-atan2(1.6 - 0.8, Vector2(d.x, d.z).length()), 0, 0)
	_ease_from(eye)

func stand() -> void:
	if not _sitting:
		return
	_sitting = false
	var eye := cam.global_position
	_stop_trick()
	global_transform = _stand_xf
	velocity = Vector3.ZERO
	_calm()
	cam.rotation = _stand_cam
	_ease_from(eye)

func _ease_from(eye: Vector3) -> void:
	_ease = (to_local(eye) - EYE).limit_length(1.5)
	cam.position = EYE + _ease

# The table game's ball goes into the right hand (the player owns it from here); null takes it away again.
func hold_ball(n: Node3D) -> void:
	_stop_trick()
	trick_next = ""
	_start_blend(0.35)
	if _ball != null and is_instance_valid(_ball):
		_ball.queue_free()
	_ball = n
	_ball_k = 0.0
	ball_wanted = false
	_on_release = Callable()
	if n != null:
		arm_r.add_child(n)
		n.position = BALL_GRIP
		n.scale = Vector3.ONE / ARM_SCALE
		n.visible = false
	elif held != null and is_instance_valid(held):
		held.visible = _arms_shown

# One-shot first-person animations: ball throw; drink ("cup" = a party cup appears for the sip).
# release(world point) is called when the ball leaves the hand.
func throw_anim(release := Callable()) -> void:
	if _act != "":
		_end_act()
	_stop_trick()
	_trick = trick_next
	trick_next = ""
	_trick_t = 0.0
	if _trick == "fade":
		var from := global_position + EYE
		var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + global_basis.z * 0.55, 1, [get_rid()]))
		_trick_back = 0.35 if hit.is_empty() else clampf(from.distance_to(hit.position) - 0.2, 0.0, 0.35)
	_act = "throw"
	acted.emit("throw")
	_act_t = 0.0
	_on_release = release
	_ball_k = 1.0

func drink_anim(_kind := "") -> void:
	if _act != "":
		_cup_next = true
		_holding = ""   # the cup comes between: the running swallow / drag is the last
		return
	_cup = Character.make_item("cup")
	cam.add_child(_cup)
	_to_held(_cup, [])
	_cup.position = Vector3(0, -2, 0)
	_act = "cup"
	acted.emit("cup")
	_act_t = 0.0
	_ball_k = 0.0

func _act_len() -> float:
	if _act == "sip" or _act == "puff":
		return _end_at
	return float(TRICKS[_trick].act) if _act == "throw" and _trick != "" else float(ACT_T[_act])

func _release_t() -> float:
	return float(TRICKS[_trick].rel) if _trick != "" else RELEASE_T

# The camera of a trick shot, on top of where it sits: fadeaway = lean and hop back, lob = follow the ball up.
func _trick_cam(dt: float) -> void:
	if _trick == "":
		return
	_trick_t += dt
	if _trick_t >= float(TRICKS[_trick].cam) or not _sitting:
		_stop_trick()
		return
	var t := _trick_t
	var tilt := 0.0
	if _trick == "fade":
		var k := smoothstep(0.0, 0.45, t) - smoothstep(0.75, 1.3, t)
		cam.position += Vector3(0, 0.07 * k + 0.05 * sin(PI * clampf(t / 0.55, 0.0, 1.0)), _trick_back * k)
		cam.rotation.z += deg_to_rad(4.0) * k
		tilt = deg_to_rad(4.0) * k
	else:   # a dip for the scoop; the eyes are back down before the ball lands
		cam.position.y -= 0.07 * sin(PI * clampf(t / 0.55, 0.0, 1.0))
		tilt = 0.52 * sin(PI * clampf((t - 0.5) / 1.2, 0.0, 1.0))
	cam.rotation.x += tilt - _trick_tilt
	_trick_tilt = tilt

# Over, or broken off (standing up, the game ends): camera and arm as before; an unthrown ball is dropped.
func _stop_trick() -> void:
	if _trick == "":
		return
	if _act == "throw":
		_act = ""
		_on_release = Callable()
		_start_blend(0.3)
	cam.rotation.x -= _trick_tilt
	_trick_tilt = 0.0
	cam.position = EYE + _ease
	_trick = ""

# A shot with someone: raise it for the toast, then down in one (looks only; the caller books the party event).
func drink_shot() -> void:
	if _mode == "two":
		return
	if _act != "":
		_cup_next = false
		_end_act()
	if Catalog.items().has("shot_glass"):
		_cup = Catalog.make("shot_glass")
	else:
		_cup = Character.make_item("cup")
		_cup.scale = Vector3.ONE * 0.6
	cam.add_child(_cup)
	_to_held(_cup, [])
	_cup.position = Vector3(0, -2, 0)
	_act = "shot"
	acted.emit("shot")
	_act_t = 0.0

# Three raps with the right fist.
func knock() -> void:
	if _mode != "two" and _act == "":
		_act = "knock"
		acted.emit("knock")
		_act_t = 0.0

# A lit cigarette inside the house (balconies are fine).
func smoking_inside() -> bool:
	if cig == null:
		return false
	var key := Rooms.room_at(global_position)
	return key != "" and not Rooms.is_balcony(key)

# C / right click: sip the beer / long drink; without one (or when it is empty), puff the cigarette.
func _sip() -> void:
	if held != null and is_instance_valid(held) and held.get_meta("item", "") == "shot":
		if Net.client():
			Net.ask("shots_job", "drink_alone")
		return   # downed by shots_job.gd (drink_shot), never sipped
	if _mode != "one" or held == null or int(held.get_meta("sips", 0)) <= 0:
		_puff()
	elif _act == "":
		_begin("sip")

func _puff() -> void:
	if cig != null and _act == "" and not _phone:
		_begin("puff")

func _begin(act: String) -> void:
	_act = act
	_act_t = 0.0
	_gulp_at = FIRST[act]
	_end_at = _gulp_at + LOWER
	_gulps = 0
	_gulp_t = -INF
	_smoke_at = INF
	acted.emit(act)

# The button of a sip / puff stays down: it goes on until it is empty, the button is up or something comes between.
func _hold_on(by: String) -> void:
	if _act == "sip" or _act == "puff":
		_holding = by

func hold_smoke() -> void:   # V, here and at the table (table_minigame.gd)
	if _act == "puff":
		_holding = "smoke"

# Never trust the release alone: it gets lost in menus, games and with the phone.
func _still_down() -> bool:
	if _menu_open("phone") or _menu_open("inventory") or get_tree().get_first_node_in_group("pause_menu") != null:
		return false
	match _holding:
		"left": return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		"right": return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	return Settings.down(_holding)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_holding = ""

# What is left in a drink / cigarette, in swallows / drags, the running one included.
func sips_left(n: Node3D) -> float:
	var left := float(n.get_meta("sips", SIPS))
	if _gulp_at == INF or _act != ("puff" if n == cig else "sip"):
		return left
	var span := DRAG if _act == "puff" else (SWALLOW if _gulps > 0 else 0.55)
	return left - clampf(1.0 - (_gulp_at - _act_t) / span, 0.0, 1.0)

# Held at the mouth (friend.gd shows it that way).
func held_at_mouth() -> bool:
	return _holding != "" and (_act == "sip" or _act == "puff")

# One frame of a sip / puff.
func _go_on() -> void:
	if _holding != "" and not _still_down():
		_holding = ""
	if _act_t >= _smoke_at:
		_smoke_at = INF
		_smoke()
	if _act_t >= _gulp_at:
		_gulp()
	elif _act == "puff" and _gulp_at == INF and _end_at == INF:   # between two drags
		if _holding == "" or cig == null:
			_end_at = _act_t + LOWER
		elif _act_t >= _gulp_t + AWAY:
			_gulp_at = _act_t + DRAG
			_end_at = _gulp_at + LOWER
	if _act != "" and _act_t >= _end_at:
		_end_act(true)

# A swallow / drag counts now.
func _gulp() -> void:
	var act := _act
	var at := _gulp_at
	var n := cig if act == "puff" else held
	_gulp_at = INF
	_gulps += 1
	if n == null or not is_instance_valid(n):
		return
	var left := int(n.get_meta("sips", SIPS)) - 1
	n.set_meta("sips", left)
	if left <= 0:
		_holding = ""   # the next beer or the cigarette takes a press of its own
	if act == "puff":
		_smoke_at = _act_t + 0.35
		_tell_party("puff")
		if _holding != "" and _act == act:
			_gulp_t = _act_t
			_end_at = INF
	else:
		if n.get_meta("item") == "long":
			_drain(n, float(left) / SIPS)
		_tell_party("long_sip" if n.get_meta("item") == "long" else "beer_sip")
		if _holding != "" and _act == act:
			_gulp_at = at + SWALLOW
			_end_at = _gulp_at + LOWER

# `ran_out`: it ended by itself, not cut short by something else.
func _end_act(ran_out := false) -> void:
	var done := _act
	if (done == "sip" or done == "puff") and not ran_out:
		_holding = ""
		if _gulps == 0:   # cut short before it counted: it still does
			_gulp()
	if done == "throw" and _on_release.is_valid():   # cut short: the ball still goes
		_release_ball()
	_act = ""
	if _cup != null and is_instance_valid(_cup):
		_cup.queue_free()
	_cup = null
	if done == "puff":
		if _smoke_at < INF:
			_smoke_at = INF
			_smoke()
		if cig != null and int(cig.get_meta("sips", SIPS)) <= 0:
			_drop_cig()
	elif done == "cup":
		_tell_party("cup")
	if ran_out and _holding != "":   # pressed while the hand was on its way down, and still held
		if done == "puff" and cig != null:
			_begin("puff")
		elif done == "sip" and held != null and int(held.get_meta("sips", 0)) > 0:
			_begin("sip")

func _tell_party(what: String) -> void:
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		party.event(what)

# 0 sober (below 20 drunk) .. 1 at 100.
func drunk_k() -> float:
	var party := get_tree().get_first_node_in_group("party")
	return clampf((float(party.drunk) - 20.0) / 80.0, 0.0, 1.0) if party != null else 0.0

# Turns the view smoothly to the world point p (also while frozen).
func look_at_point(p: Vector3, secs := 0.4) -> void:
	var d := p - (global_position + EYE)
	_look_from = Vector2(rotation.y, cam.rotation.x)
	_look_to = Vector2(rotation.y + angle_difference(rotation.y, atan2(-d.x, -d.z)),
		clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.5, 1.5))
	_look_secs = maxf(secs, 0.01)
	_look_t = 0.0
	_calm_view()

# A conversation with `who` (null = over): stands still, nobody can push them away, and the view stays on the other's face.
func hold_talk(who: Node3D) -> void:
	if who == talk_to:
		return
	talk_to = who
	if who != null:
		_holding = ""
		kb = Vector3.ZERO
		_calm()
		look_at_point(_face_of(who))

func _face_of(who: Node3D) -> Vector3:
	var neck: Node3D = who.joints.get("neck") if "joints" in who else null
	return neck.global_transform * Vector3(0, 0.15, 0) if neck != null else who.global_position + Vector3(0, 1.55, 0)

func _turn(dt: float) -> void:
	if talk_to != null and is_instance_valid(talk_to):
		var d := _face_of(talk_to) - (global_position + EYE)
		var to := Vector2(atan2(-d.x, -d.z), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.2, 1.2))
		if _look_t < 1.0:   # still turning to them: aim at where they are now
			_look_to = Vector2(_look_from.x + angle_difference(_look_from.x, to.x), to.y)
		else:
			var k := 1.0 - exp(-10.0 * dt)
			rotation.y += angle_difference(rotation.y, to.x) * k
			cam.rotation.x = lerpf(cam.rotation.x, to.y, k)
			_calm_view()
	if _look_t >= 1.0:
		return
	_look_t = minf(_look_t + dt / _look_secs, 1.0)
	var at := _look_from.lerp(_look_to, smoothstep(0.0, 1.0, _look_t))
	rotation.y = at.x
	cam.rotation.x = at.y
	_trick_tilt = 0.0   # overwritten just now

# Someone at `from` grabs your arm and pulls.
func tug(from: Vector3) -> void:
	var d := from - global_position
	d.y = 0.0
	if talk_to == null:
		kb = d.normalized() * 1.8
	_calm()
	shake = 0.2
	flinch = 1.0

# Hides / shows the first-person arms and whatever they carry.
func show_arms(on: bool) -> void:
	_arms_shown = on
	arms.visible = on
	for n: Node3D in [held, cig, key_prop]:
		if n != null and is_instance_valid(n):
			n.visible = on

# The left hand lifts the phone into view / puts it away (phone.gd draws the screen once it is up).
func phone(on: bool) -> void:
	if on == _phone:
		return
	_phone = on
	_tap_t = 1.0
	if on:
		_holding = ""
		if _act == "puff":
			_act = ""
		_prepare_phone_view()

func hands_full() -> bool:
	return held != null and is_instance_valid(held) and _mode == "two"

func phone_k() -> float:
	return _phone_k

# The thumb taps the screen (`n` times).
func phone_tap(n := 1) -> void:
	_tap_t = 0.0
	_taps = n

# Whole pixels the held phone is off its resting place: a little of the step, and the drunk drift.
func phone_offset() -> Vector2:
	var drift := Vector2(sin(_phone_t * 1.3) * 3.0, sin(_phone_t * 2.1) * 2.0) * drunk_k()
	return (Vector2(arms.position.x, -arms.position.y) * (PH_F / PH_D) * 0.35 + drift).round()

# [picture behind the panel, picture in front of it]
func phone_views() -> Array[Texture2D]:
	return [_ph_views[0].get_texture(), _ph_views[1].get_texture()]

# ---------- the hand with the phone ----------
# Modelled straight in screen pixels (320x240) at a depth, so it lines up with phone.gd's panel. It lives in the world
# (same lights as the arms) on two visual layers only its own two cameras see; their pictures go under / over the panel.
const PH_F := 171.38                      # focal length in px at 70 degrees
const PH_D := 0.40                        # depth of the phone's front
const PH_RECT := Rect2(100, 24, 150, 204) # the panel on screen (phone.gd X, Y_UP, SIZE)
const PH_BACK := 1 << 18
const PH_FRONT := 1 << 19
const PH_LIGHT := 1 << 17                 # a camera only gets the lights on layers it sees

static func _px(x: float, y: float, d: float) -> Vector3:
	return Vector3((x - 160.0) * d / PH_F, (120.0 - y) * d / PH_F, -d)

# Rings [x px, y px, depth, half width px, half thickness px].
func _tube(parent: Node3D, rings: Array, mat: Material, layer: int, off := Vector3.ZERO) -> void:
	var path := []
	var rad := []
	for r: Array in rings:
		var d: float = r[2]
		path.append(_px(r[0], r[1], d) - off)
		rad.append(Vector2(r[3], r[4] if r.size() > 4 else r[3]) * d / PH_F)
	var mi := _loft(path, rad, mat, 1.0, 8, Vector3.BACK)
	mi.layers = layer
	parent.add_child(mi)

# Flat rounded rectangle of the phone at depth d, unshaded like the panel.
func _slab(rect: Rect2, radius: float, d: float, col: Color) -> void:
	var sh := Shader.new()
	sh.code = VIEW_SHADER.code.replace("specular_disabled, diffuse_lambert", "unshaded")
	var m := _arm_mat(col)
	m.shader = sh
	var pts := []
	var corners := [rect.position + Vector2(radius, radius), Vector2(rect.end.x - radius, rect.position.y + radius),
		rect.end - Vector2(radius, radius), Vector2(rect.position.x + radius, rect.end.y - radius)]
	for i in 4:
		for k in 4:
			var p: Vector2 = corners[i] + Vector2.from_angle(PI + i * PI * 0.5 + k * PI / 6.0) * radius
			pts.append(_px(p.x, p.y, d))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid := _px(rect.get_center().x, rect.get_center().y, d)
	for i in pts.size():
		for v: Vector3 in [mid, pts[i], pts[(i + 1) % pts.size()]]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.layers = PH_BACK
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ph_body.add_child(mi)

func _build_phone_hand(skin: Material, light: Material) -> void:
	_ph = Node3D.new()
	_ph.visible = false
	cam.add_child(_ph)
	_ph_body = Node3D.new()
	_ph.add_child(_ph_body)
	var r := PH_RECT
	_slab(r.grow(1), 11, PH_D + 0.014, Color(0.02, 0.02, 0.03))
	_slab(r, 10, PH_D + 0.002, Color(0.05, 0.05, 0.07))
	_slab(r.grow(-1), 9, PH_D + 0.001, Color(0.24, 0.26, 0.31))
	var screen := Rect2(r.position + Vector2(7, 8), Vector2(136, 188))
	_slab(screen, 1, PH_D, Color(0.93, 0.94, 0.93))
	_slab(Rect2(screen.position, Vector2(136, 16)), 1, PH_D - 0.001, Color(0.10, 0.36, 0.40))
	# A hand of the same size as the arms', flat on the BACK of the phone: forearm from the bottom edge, the heel
	# showing at the lower corner, the fingers behind the phone (the panel hides them).
	_tube(_ph, [[58, 344, 0.40, 25, 21], [71, 290, 0.42, 20, 16], [80, 250, 0.43, 14.5, 11.5], [85, 233, 0.44, 15, 11],
		[93, 219, 0.45, 21, 11], [106, 204, 0.455, 23, 9], [119, 190, 0.455, 21, 7], [124, 184, 0.455, 12, 4]], skin, PH_BACK)
	# index .. little finger: knuckle, two joints, tip
	for f: Array in [[108, 180, 113, 154, 120, 135, 126, 122], [118, 186, 130, 162, 142, 145, 152, 134],
			[126, 194, 143, 175, 158, 162, 169, 153], [132, 203, 150, 192, 163, 184, 172, 178]]:
		_tube(_ph, [[f[0], f[1], 0.45, 6.5], [f[2], f[3], 0.45, 6.2], [f[4], f[5], 0.45, 5.6],
			[f[6], f[7], 0.45, 3.8]], skin, PH_BACK)
	# thumb: its ball round the lower corner, the tip resting on the frame
	var pivot := _px(86, 230, 0.39)
	_ph_thumb = Node3D.new()
	_ph_thumb.position = pivot
	_ph.add_child(_ph_thumb)
	_tube(_ph_thumb, [[81, 241, 0.43, 11, 9], [87, 224, 0.40, 10.5, 9], [93, 208, 0.385, 8.2, 7.5],
		[98, 198, 0.38, 7, 6.5], [102, 188, 0.378, 6.6, 6], [106, 182, 0.378, 5, 4.5], [107.5, 179.5, 0.378, 2.2]],
		light, PH_FRONT, pivot)
	var nail := _arm_mat(_skin_tint(Color(1.0, 0.72, 0.62)))
	_tube(_ph_thumb, [[100, 190, 0.355, 1.2], [102, 187, 0.355, 3], [104.5, 183, 0.355, 2.8], [105.8, 181, 0.358, 1]],
		nail, PH_FRONT, pivot)
	# the screen lights the hand: without it, a lamp behind the hand leaves only the blue night light on it
	var glow := OmniLight3D.new()
	glow.position = _px(120, 60, 0.18)
	glow.omni_range = 0.7
	glow.light_energy = 0.25
	glow.layers = PH_LIGHT
	glow.light_color = Color(1.0, 0.9, 0.8)
	glow.light_cull_mask = PH_BACK | PH_FRONT
	_ph.add_child(glow)
	cam.cull_mask &= ~(PH_BACK | PH_FRONT)
	for layer: int in [PH_BACK, PH_FRONT]:
		var v := SubViewport.new()
		v.size = Vector2i(320, 240)
		v.transparent_bg = true
		v.gui_disable_input = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var c := Camera3D.new()
		c.fov = 70.0
		c.near = 0.05
		c.cull_mask = layer | PH_LIGHT
		v.add_child(c)
		add_child(v)
		_ph_views.append(v)
		_ph_cams.append(c)

# The same world (and lights) as the player's eyes, without the sky.
func _prepare_phone_view() -> void:
	var world := get_viewport().find_world_3d()
	var env: Environment = null
	if world.environment != null:
		env = world.environment.duplicate()
		env.background_mode = Environment.BG_CLEAR_COLOR
	for i in 2:
		_ph_views[i].world_3d = world
		_ph_cams[i].environment = env
		_ph_cams[i].current = true
	for light: Node in get_tree().root.find_children("*", "Light3D", true, false):
		(light as Light3D).layers |= PH_LIGHT

func _animate_phone(dt: float) -> void:
	if hands_full():
		_phone_k = 0.0
	else:
		_phone_k = move_toward(_phone_k, 1.0 if _phone else 0.0, dt / 0.3)
	_phone_t += dt
	_ph.visible = _arms_shown and _phone_k > 0.0
	for v: SubViewport in _ph_views:
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _ph.visible else SubViewport.UPDATE_DISABLED
	var away := _phone or _phone_k > 0.35
	if away != _left_away:
		_left_away = away
		_start_blend(0.15 if away else 0.25)
	if not _ph.visible:
		return
	# coming up from below, tilted back and leaning in
	var out := 1.0 - smoothstep(0.0, 1.0, _phone_k)
	var turn := Basis.from_euler(Vector3(-0.8 * out, 0.0, 0.3 * out))
	var pivot := _px(160, 250, PH_D)
	_ph.transform = Transform3D(turn, pivot - turn * pivot + Vector3(-0.06, -0.52, 0.0) * out)
	_ph_body.visible = _phone_k < 1.0
	var tap := 0.0
	if _tap_t < 1.0:
		_tap_t = minf(_tap_t + dt / (0.22 * _taps), 1.0)
		tap = absf(sin(_tap_t * PI * _taps))
	_ph_thumb.rotation.z = -0.22 * tap

func _process(_dt: float) -> void:
	if _ph.visible:
		for c: Camera3D in _ph_cams:
			c.global_transform = cam.global_transform

# Out of breath, now and then: about every 5th real sprint, once it has run for a second.
func _pant(dt: float) -> void:
	if not sprinting or Vector2(velocity.x, velocity.z).length() < WALK + 0.5:
		if not sprinting:
			_sprint_t = 0.0
		return
	var before := _sprint_t
	_sprint_t += dt
	if before >= 1.0 or _sprint_t < 1.0:
		return
	_sprints += 1
	if _sprints >= _huss_at and not is_instance_valid(_huss):
		_huss = Sfx.play_any(self, "huss", -7.0)
		_sprints = 0
		_huss_at = randi_range(3, 5) if drunk_k() > 0.5 else randi_range(4, 6)

# The long drink's liquid (the opaque cylinder of radius < glass) sinks with every sip.
func _drain(n: Node3D, k: float) -> void:
	var meshes := n.find_children("*", "MeshInstance3D", true, false)
	if meshes.size() < 2:
		return
	var liquid := meshes[1] as MeshInstance3D
	var h: float = liquid.mesh.get_aabb().size.y
	liquid.visible = k > 0.0
	liquid.scale.y = maxf(k, 0.01)
	liquid.position.y = 0.005 + h * k * 0.5
	for m: MeshInstance3D in meshes:
		if m.has_meta("ice"):   # the ice floats down with it
			m.position.y = clampf(0.005 + h * k, 0.016, float(m.get_meta("ice")))

# A little grey cloud blown forward after a puff.
func _smoke() -> void:
	var sm := CPUParticles3D.new()
	sm.one_shot = true
	sm.explosiveness = 0.6
	sm.amount = 10
	sm.lifetime = 1.6
	sm.direction = -cam.global_basis.z
	sm.spread = 14.0
	sm.initial_velocity_min = 0.2
	sm.initial_velocity_max = 0.45
	sm.gravity = Vector3(0, 0.12, 0)
	sm.damping_min = 0.15
	sm.damping_max = 0.25
	SmokePuff.dress(sm, 0.4)
	get_parent().add_child(sm)
	sm.global_position = cam.global_transform * Vector3(0.02, -0.12, -0.35)
	sm.emitting = true
	get_tree().create_timer(2.5).timeout.connect(sm.queue_free)

# P: beer / long drink goes onto the surface looked at (within reach) or the floor; a cigarette is dropped.
func _put_down() -> void:
	_holding = ""
	if held == null or not is_instance_valid(held):
		_drop_cig()
		return
	if str(held.get_meta("item", "")).begins_with("crate_"):   # a crate you no longer want: gone (the shelves never run out)
		take().queue_free()
		if Net.client():
			Net.ask_put(Vector3.INF)
		return
	if _mode != "one" and _mode != "bag":
		return   # receivers belong to their job
	var space := get_world_3d().direct_space_state
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * REACH)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
		var fwd := -global_basis.z * 0.55
		var top := global_position + Vector3(0, 1.0, 0) + fwd
		if not hit.is_empty():   # facing a wall: stay on this side of it
			var flat: Vector3 = (hit["position"] as Vector3) - from
			flat.y = 0.0
			top = global_position + Vector3(0, 1.0, 0) + fwd.limit_length(maxf(flat.length() - 0.1, 0.0))
		q = PhysicsRayQueryParameters3D.create(top, top - Vector3(0, 4, 0))
		q.exclude = [get_rid()]
		hit = space.intersect_ray(q)
	if hit.is_empty():
		return
	var at: Vector3 = hit["position"]
	if str(held.get_meta("item", "")).begins_with("trash_bag"):
		at = bag_at(space, at, global_position)
	if Zone.blocks(get_tree(), at):
		var jobs := get_tree().get_first_node_in_group("jobs")
		if jobs != null and jobs.has_node("hud"):
			jobs.get_node("hud").flash("Not here, people are playing", 2.0)
		return
	var n := take()
	if Net.client():   # the real one is on the host
		n.queue_free()
		Net.ask_put(at)
		return
	get_parent().add_child(n)
	n.global_position = at
	if str(n.get_meta("item", "")).begins_with("trash_bag"):
		make_pickup(n)
	else:
		n.add_to_group("empties")

# Does a trash bag fit there, clear of walls, furniture and window frames?
static func bag_fits(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.18
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 1
	q.transform.origin = at + Vector3(0, 0.24, 0)
	return space.intersect_shape(q, 1).is_empty()

# Where a bag meant for `at` goes: there if it fits, else the nearest free floor on the way back to `feet` or round them.
static func bag_at(space: PhysicsDirectSpaceState3D, at: Vector3, feet: Vector3) -> Vector3:
	if bag_fits(space, at):
		return at
	var tries: Array[Vector3] = []
	for k in range(1, 7):
		tries.append(at.lerp(feet, k / 6.0))
	for r: float in [0.3, 0.5, 0.8, 1.2]:
		for k in 12:
			tries.append(feet + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * k / 12.0))
	for t: Vector3 in tries:
		var from := Vector3(t.x, feet.y + 0.4, t.z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 1.2, 0), 1))
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7 or not bag_fits(space, hit["position"]):
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3(0, 0.4, 0), from, 1)).is_empty():
			return hit["position"]
	return feet

# A trash bag standing around: E picks it up again.
func make_pickup(n: Node3D) -> void:
	n.add_to_group("trash_bags")
	if n.get_node_or_null("Hotspot") == null:
		Hotspot.make(n, Vector3(0.5, 0.6, 0.5), Vector3(0, 0.3, 0), func() -> void: Net.who().hold(n), "Pick up the trash bag")

# ---------- held materials ----------

static func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var xf := mi.transform
		var p := mi.get_parent()
		while p != n:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b: AABB = xf * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

# Swaps every mesh material under n for its held version; shared materials are never edited.
func _to_held(n: Node3D, record: Array) -> void:
	for c: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var over := []
		record.append([mi, mi.material_override, over, mi.cast_shadow])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.material_override != null:
			mi.material_override = _held_mat(mi.material_override)
		elif mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				over.append(mi.get_surface_override_material(i))
				var src := mi.get_active_material(i)
				if src != null:
					mi.set_surface_override_material(i, _held_mat(src))

func _restore(record: Array) -> void:
	for r: Array in record:
		if not is_instance_valid(r[0]):
			continue
		var mi: MeshInstance3D = r[0]
		mi.material_override = r[1]
		var over: Array = r[2]
		for i in over.size():
			mi.set_surface_override_material(i, over[i])
		mi.cast_shadow = r[3]
	record.clear()

func _held_mat(src: Material) -> Material:
	if _held_mats.has(src):
		return _held_mats[src]
	var m := ShaderMaterial.new()
	m.shader = HELD_SHADER
	var s := src as ShaderMaterial
	var std := src as BaseMaterial3D
	if s != null and s.shader == WORLD_SHADER:
		for p: String in ["tex", "tint", "density"]:
			var v: Variant = s.get_shader_parameter(p)
			if v != null:
				m.set_shader_parameter(p, v)
	elif std != null:
		if std.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			if _glass_shader == null:
				_glass_shader = Shader.new()
				_glass_shader.code = HELD_SHADER.code.replace("//ALPHA", "ALPHA = alpha;")
			m.shader = _glass_shader
			m.set_shader_parameter("alpha", std.albedo_color.a)
		var tex: Texture2D = std.albedo_texture
		if tex == null:
			var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
			img.fill(Color.WHITE)
			tex = ImageTexture.create_from_image(img)
		m.set_shader_parameter("tex", tex)
		m.set_shader_parameter("tint", std.albedo_color)
		if std.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			m.set_shader_parameter("glow", 1.0)
	else:
		return src
	_held_mats[src] = m
	return m

static func _collide(n: Node, on: bool) -> void:
	for c: Node in n.find_children("*", "CollisionObject3D", true, false):
		var co := c as CollisionObject3D
		if on:
			co.collision_layer = int(co.get_meta("held_layer", co.collision_layer))
		else:
			co.set_meta("held_layer", co.collision_layer)
			co.collision_layer = 0

func get_hit(from: Vector3) -> void:
	var d := global_position - from
	d.y = 0.0
	if d.length() < 0.01:
		d = global_basis.z
	_holding = ""
	kb = d.normalized() * 3.0
	_calm()
	shake = 0.3
	flinch = 1.0
	var jobs := get_tree().get_first_node_in_group("jobs")   # the fist fight has its own sounds
	if (jobs == null or not jobs.busy) and Time.get_ticks_msec() - _hurt_ms >= 800:
		_hurt_ms = Time.get_ticks_msec()
		Sfx.play_any(self, "hurt")

# Double-tap forward (second press within DOUBLE_TAP of release) or run sprints; ends when forward is released.
# Somebody's arm lies over the player's shoulder (jobs/fresh_air_job.gd): slower, no sprint, the walk sways. null = let go.
func lean_on(who: Node3D) -> void:
	leaning = who
	lean_lock = false
	lean_to = Vector3.INF
	lean_off = Callable()

func _leads() -> bool:   # has them by the wrist
	return leaning != null and is_instance_valid(leaning) and leaning.get("_led") == self

# Their weight on the view: down with them while they are on the floor, then a pull to their side whenever they drop into
# the shoulder, more in a stumble. Small on purpose; the roll stays under 3 degrees with everything else on top.
func _lean_view(dt: float) -> void:
	var want := [0.0, 0.0, 0.0, 0.0]
	if leaning != null and is_instance_valid(leaning) and leaning.has_method("stumbling"):
		var over: float = leaning.arm_over
		var low: float = leaning.low() * (1.0 - over)
		var duck := sin(PI * clampf(over * 1.15 - 0.1, 0.0, 1.0))
		var go := clampf(Vector2(velocity.x, velocity.z).length() / 1.2, 0.0, 1.0) * over
		var ph: float = float(leaning.get("_phase")) * TAU
		var weak := maxf(0.0, -cos(ph)) * go
		var st: float = leaning.stumbling()
		want = [0.022 * weak - 0.012 * go * maxf(0.0, cos(ph)) + 0.05 * st,
			-0.42 * low - 0.10 * duck - 0.018 * over - 0.026 * weak - 0.05 * st,
			-0.010 * over - 0.016 * weak - 0.016 * st, -0.012 * weak - 0.02 * st]
		if lean_lock and over < 0.9 and _look_t >= 1.0 and _mouse_turn < 0.02:   # the eyes go up with them
			var d := leaning.global_position + Vector3(0, lerpf(1.35, 0.55, low), 0) - cam.global_position
			var to := lerpf(atan2(d.y, Vector2(d.x, d.z).length()), -0.10, smoothstep(0.2, 0.8, over))
			cam.rotation.x = lerpf(cam.rotation.x, to, 1.0 - exp(-3.0 * dt))
	for i in 4:
		_lean_cam[i] = lerpf(_lean_cam[i], want[i], 1.0 - exp(-10.0 * dt))
	if absf(_lean_cam[0]) + absf(_lean_cam[1]) + absf(_lean_cam[2]) < 0.0002:
		return
	cam.position += Vector3(_lean_cam[0], _lean_cam[1], 0)
	cam.rotation.z = clampf(cam.rotation.z + (_lean_cam[2] as float), -0.05, 0.05)
	cam.rotation.y += _lean_cam[3]

# The arm of `side` while somebody hangs on: both hands on the wrist (pulling), then the left one keeps it on the shoulder
# and the right one goes round their back. `pose` = what the arm would do otherwise.
func _lean_pose(side: int, pose: Transform3D) -> Transform3D:
	if not _leads() or (side < 0 and _left_away):
		return pose
	var over: float = leaning.arm_over
	var inv := (cam.global_transform * arms.transform).affine_inverse()
	var wr: Transform3D = leaning.wrist()
	var k := smoothstep(0.55, 1.0, over)
	var at := wr.origin.lerp(leaning.grip_point(), k)
	var axis: Vector3 = wr.basis.z.lerp(leaning.grip_axis(), k).normalized()
	if side > 0:
		at -= axis * 0.12
	var elbow := global_transform * Vector3((0.24 if side > 0 else lerpf(-0.24, -0.40, over)), lerpf(1.18, 0.95, over) + cam.position.y - EYE.y, lerpf(0.05, -0.22, over))
	var hold := _hold_pose(inv * at, inv.basis * axis, inv * elbow, side)
	if side > 0 and over > 0.0:   # round the back: thumb up, the fingers come out at their far side
		var to: Vector3 = leaning.global_transform * Vector3(-0.17, 1.10, -0.13)
		var z := (global_transform * Vector3(0.24, 1.02, 0.14) - to).normalized()
		var x := Vector3.DOWN.slide(z).normalized()
		var b := Basis(x, z.cross(x), z)
		var round := inv * Transform3D(b, to + z * 0.10)
		hold = hold.interpolate_with(round, smoothstep(0.25, 0.8, over))
	return pose.interpolate_with(hold, smoothstep(0.0, 1.0, _lean_w))

# A hand closed round a wrist at `at` whose forearm runs along `axis` (to its hand); own elbow at `elbow`. Arms space.
static func _hold_pose(at: Vector3, axis: Vector3, elbow: Vector3, side: int) -> Transform3D:
	var x := axis * float(side)   # the thumb points up their arm
	var z := (elbow - at).slide(x).normalized()
	var b := Basis(x, z.cross(x), z)
	return Transform3D(b, at - b * (GRIP_GLASS * Vector3(side, 0.62, 1)) * ARM_SCALE)

# Behind their back the right arm has to be covered by them: the same skin with its real depth.
func _lean_depth(on: bool) -> void:
	if on == not _lean_far.is_empty():
		return
	if not on:
		for mi in _lean_far:
			mi.material_override = mi.get_meta("near")
		_lean_far.clear()
		return
	var sh: Shader = load("res://shaders/psx_viewmodel.gdshader")
	var real := Shader.new()
	real.code = sh.code.replace("clip.z = (0.9 + 0.1 * (clip.z / clip.w)) * clip.w;", "")
	var made := {}
	for mi: MeshInstance3D in arm_r.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as ShaderMaterial
		if m == null:
			continue
		if not made.has(m):
			made[m] = m.duplicate()
			(made[m] as ShaderMaterial).shader = real
		mi.set_meta("near", m)
		mi.material_override = made[m]
		_lean_far.append(mi)

# How much the arms run (0..1). Split screen: a thumb is lifted and pushed to the rim again up to three times a second, so
# the look only follows once it lasts, and softly. The running itself does not wait.
func _think_run(dt: float) -> void:
	if not Settings.pane:
		_run_k = float(sprinting)
		return
	_run_t = 0.0 if sprinting == _run_look else _run_t + dt
	if _run_t >= (RUN_IN if sprinting else RUN_OUT):
		_run_look = sprinting
		_run_t = 0.0
	_run_k = move_toward(_run_k, float(_run_look), dt / RUN_FADE)

func _update_sprint(inp: Vector2) -> void:
	var w := Settings.down("forward")
	var now := Time.get_ticks_msec() / 1000.0
	if w and not w_down and now - last_w_release < DOUBLE_TAP:
		tap_sprint = true
	elif not w:
		if w_down: last_w_release = now
		tap_sprint = false
	w_down = w
	sprinting = tap_sprint or (Settings.down("run") and inp != Vector2.ZERO)
	var party := get_tree().get_first_node_in_group("party")
	if (held != null and get_meta("no_sprint", false)) or (party != null and party.meltdown):
		sprinting = false

func _arm_mat(col: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/psx_viewmodel.gdshader")
	var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	m.set_shader_parameter("tex", ImageTexture.create_from_image(img))
	m.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _mesh(parent: Node3D, m: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO, scl := Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# Lofted 8-sided tube along `path` with per-ring (half-width, half-thickness) radii, smooth normals,
# both ends capped. s = -1 mirrors x (left arm) and flips winding.
func _loft(path: Array, radii: Array, mat: Material, s := 1.0, sides := 8, up := Vector3.UP) -> MeshInstance3D:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var idx := PackedInt32Array()
	var n := path.size()
	for i in n:
		var p: Vector3 = path[i]
		var t: Vector3 = (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		var sd := t.cross(up).normalized()
		var v := sd.cross(t)
		var r: Vector2 = radii[i]
		for k in sides:
			var a := TAU * k / sides
			var pos := p + sd * cos(a) * r.x + v * sin(a) * r.y
			var nm := (sd * cos(a) / r.x + v * sin(a) / r.y).normalized()
			vs.append(Vector3(pos.x * s, pos.y, pos.z))
			ns.append(Vector3(nm.x * s, nm.y, nm.z))
	for i in n - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			var q := [i * sides + k, i * sides + k2, (i + 1) * sides + k, (i + 1) * sides + k2]
			var tris := [q[0], q[1], q[2], q[1], q[3], q[2]]
			if s < 0.0: tris.reverse()
			idx.append_array(PackedInt32Array(tris))
	var last := (n - 1) * sides
	var cp: Vector3 = path[n - 1]
	var ct: Vector3 = (path[n - 1] - path[n - 2]).normalized()
	vs.append(Vector3(cp.x * s, cp.y, cp.z))
	ns.append(Vector3(ct.x * s, ct.y, ct.z))
	var ci := vs.size() - 1
	for k in sides:
		var tri := [ci, last + k, last + (k + 1) % sides]
		if s < 0.0: tri.reverse()
		idx.append_array(PackedInt32Array(tri))
	var rt: Vector3 = (path[0] - path[1]).normalized()   # the rear end, too: raised or stretched arms show it
	vs.append(Vector3(path[0].x * s, path[0].y, path[0].z))
	ns.append(Vector3(rt.x * s, rt.y, rt.z))
	for k in sides:
		var tri := [ci + 1, (k + 1) % sides, k]
		if s < 0.0: tri.reverse()
		idx.append_array(PackedInt32Array(tri))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# finger: knuckle at origin, one segment, then a second joint (meta "tip") with the last two; returns the pivot node
func _finger(parent: Node3D, pos: Vector3, len: float, r: float, curl: Array, splay: float, mat: Material, s: float) -> Node3D:
	var f := Node3D.new()
	f.position = Vector3(pos.x * s, pos.y, pos.z)
	parent.add_child(f)
	var lens := [0.45, 0.31, 0.24]
	var rs := [1.0, 0.96, 0.9, 0.62]
	var pts := [Vector3.ZERO]
	for i in 3:
		var a: float = deg_to_rad(curl[i])
		pts.append((pts[i] as Vector3) + Vector3(sin(splay), -sin(a), -cos(a)).normalized() * len * lens[i])
	var rad := []
	for k: float in rs:
		rad.append(Vector2(r * k, r * k * 0.92))
	f.add_child(_loft([Vector3(0, -0.002, 0.016), pts[0], pts[1]], [rad[0], rad[0], rad[1]], mat, s, 6))
	var tip := Node3D.new()
	var at: Vector3 = pts[1]
	tip.position = Vector3(at.x * s, at.y, at.z)
	f.add_child(tip)
	var back: Vector3 = (pts[1] - pts[2]) * 0.2   # overlaps the first segment, so the bent joint stays closed
	tip.add_child(_loft([back, pts[2] - at, pts[3] - at], [rad[1], rad[2], rad[3]], mat, s, 6))
	f.set_meta("tip", tip)
	return f

# A tint of the hands, carried over to the avatar's skin.
func _skin_tint(c: Color) -> Color:
	var s: Color = Templates.avatar().skin
	return Color(c.r * s.r / ARM_SKIN.r, c.g * s.g / ARM_SKIN.g, c.b * s.b / ARM_SKIN.b)

func _build_arms() -> void:
	arms = Node3D.new()
	cam.add_child(arms)
	var skin := _arm_mat(_skin_tint(Color(1.0, 0.6, 0.44)))
	var light := _arm_mat(_skin_tint(Color(1.0, 0.64, 0.48)))
	for side in [-1, 1]:
		var s := float(side)
		var a := Node3D.new()
		# origin = wrist; forearm extends back (+z), hand forward (-z)
		a.scale = Vector3.ONE * 1.3
		a.position = Vector3(0.21 * s, -0.245, -0.40)
		a.rotation = Vector3(deg_to_rad(17.0), deg_to_rad(13.0 * s), deg_to_rad(-52.0 * s))
		arms.add_child(a)
		a.set_meta("base_pos", a.position)
		a.set_meta("base_rot", a.rotation)
		# forearm and hand overlap in the wrist, so that it can bend (_bend_wrist)
		var fore := _loft([Vector3(0, 0, 0.7), Vector3(0, 0, 0.42), Vector3(0, 0.002, 0.18), Vector3(0, 0.0, 0.0),
			Vector3(0, 0, -0.012), Vector3(0, 0, -0.02)], [Vector2(0.04, 0.036), Vector2(0.036, 0.032), Vector2(0.031, 0.026),
			Vector2(0.026, 0.02), Vector2(0.022, 0.016), Vector2(0.012, 0.009)], skin, s)
		a.add_child(fore)
		a.set_meta("fore", fore)
		a.add_child(_loft([Vector3(0, 0, 0.022), Vector3(0, 0, 0.012), Vector3(0, 0.0, 0.0),
			Vector3(0, 0.002, -0.045), Vector3(0, 0.007, -0.085), Vector3(0, 0.008, -0.112)], [Vector2(0.012, 0.009),
			Vector2(0.022, 0.016), Vector2(0.026, 0.02), Vector2(0.036, 0.021), Vector2(0.041, 0.018), Vector2(0.038, 0.012)], skin, s))
		var fl: Array = []
		# index .. pinky (index nearest the thumb = -x for the right hand)
		var xs := [-0.027, -0.009, 0.009, 0.027]
		var ls := [0.086, 0.094, 0.088, 0.070]
		var cu := [[8, 26, 40], [12, 32, 46], [16, 38, 52], [22, 44, 58]]
		for i in 4:
			var kp := Vector3(xs[i], 0.006, -0.1 - (0.004 if i in [1, 2] else 0.0))
			var f := _finger(a, kp, ls[i], 0.0112, cu[i], deg_to_rad(float(i - 1) * 2.0), skin, s)
			f.set_meta("ph", float(i) * 0.9 + (0.5 if side > 0 else 0.0))
			fl.append(f)
		a.set_meta("fingers", fl)
		# thumb tucked toward the palm
		var tp := [Vector3(-0.008, -0.004, -0.015), Vector3(-0.022, -0.008, -0.04), Vector3(-0.029, -0.012, -0.062),
			Vector3(-0.026, -0.015, -0.08), Vector3(-0.02, -0.016, -0.09)]
		var tr := [Vector2(0.015, 0.012), Vector2(0.0135, 0.012), Vector2(0.0115, 0.0105), Vector2(0.0105, 0.0095), Vector2(0.006, 0.0055)]
		var tpath := []
		for q: Vector3 in tp: tpath.append(q)
		var thumb := _loft(tpath, tr, light, s)
		a.add_child(thumb)
		# gripping: the thumb comes round the near side of the glass, against the fingers
		var grip := _loft([Vector3(-0.012, -0.002, -0.012), Vector3(-0.026, -0.020, -0.034), Vector3(-0.024, -0.046, -0.047),
			Vector3(-0.014, -0.070, -0.055), Vector3(-0.004, -0.084, -0.068)], tr, light, s)
		grip.visible = false
		a.add_child(grip)
		a.set_meta("thumbs", [thumb, grip])
		# pinching a table tennis ball: the thumb reaches under it
		var pinch := _loft([Vector3(-0.012, -0.002, -0.012), Vector3(-0.03, -0.018, -0.04), Vector3(-0.042, -0.036, -0.07),
			Vector3(-0.042, -0.054, -0.10), Vector3(-0.036, -0.064, -0.124)], tr, light, s)
		pinch.visible = false
		a.add_child(pinch)
		a.set_meta("pinch", pinch)
		# carrying with both hands: one thumb for crates, one for receivers (carry_grips.gd)
		var hooks: Array = []
		for q: Array in Grips.THUMBS:
			var hook := _loft(q, tr, light, s)
			hook.visible = false
			a.add_child(hook)
			hooks.append(hook)
		var ball := _loft([Vector3(0, 0, 0.018), Vector3(0, 0, 0.009), Vector3.ZERO, Vector3(0, 0, -0.009), Vector3(0, 0, -0.018)],
			[Vector2(0.012, 0.01), Vector2(0.023, 0.019), Vector2(0.0255, 0.021), Vector2(0.023, 0.019), Vector2(0.012, 0.01)], skin, s)
		ball.visible = false
		a.add_child(ball)
		a.set_meta("ball", ball)
		a.set_meta("hooks", hooks)
		var pose := Transform3D(Basis.from_euler(a.rotation), a.position)
		if side < 0:
			arm_l = a
			_shown[0] = pose
		else:
			arm_r = a
			_shown[1] = pose
	skin_mats = [skin, light]
	ph_skin = skin.duplicate()
	_build_phone_hand(ph_skin, light.duplicate())   # the thumb lies on the screen: no glow there

func _animate_arms(dt: float, speed: float) -> void:
	idle_t += dt
	press_t = minf(press_t + dt * 4.0, 1.0)
	flinch = maxf(flinch - dt * 2.5, 0.0)
	if shake > 0.0:
		shake = maxf(shake - dt, 0.0)
		var m := shake / 0.3 * 0.03
		cam.h_offset = randf_range(-m, m)
		cam.v_offset = randf_range(-m, m)
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
	var moving := speed > 0.5
	var amp := lerpf(0.02, 0.04, _run_k)
	var freq := lerpf(9.0, 13.0, _run_k)
	if moving: bob += dt * freq
	else: bob = lerpf(bob, round(bob / PI) * PI, 1.0 - exp(-8.0 * dt))
	var k := 1.0 if moving else 0.0
	sway = sway.lerp(Vector2.ZERO, 1.0 - exp(-8.0 * dt))
	var sw := sway.limit_length(0.05)
	arms.position = Vector3(
		cos(bob * 0.5) * amp * swing_k - sw.x,
		-absf(sin(bob * 0.5)) * amp * swing_k + sw.y + 0.003 * sin(idle_t * 1.7), 0)
	var party := get_tree().get_first_node_in_group("party")
	var nerves: float = party.strain() if party != null and party.has_method("strain") else 0.0
	_nerves = lerpf(_nerves, clampf((nerves - 0.35) / 0.65, 0.0, 1.0), 1.0 - exp(-2.0 * dt))
	if _nerves > 0.001:   # the hands tremble, with what they hold (looks only); about 2.5 px at full stress
		var amp_n := 0.006 * pow(_nerves, 1.2) * (0.8 + 0.2 * sin(idle_t * 2.3))
		arms.position += Vector3(sin(idle_t * 47.0), sin(idle_t * 61.0 + 1.0), 0) * amp_n
	arms.rotation.z = lerpf(arms.rotation.z, -sw.x * 1.2, 1.0 - exp(-10.0 * dt))
	if _run_k > 0.5:
		arms.rotation.x = lerpf(arms.rotation.x, deg_to_rad(8.0), 1.0 - exp(-10.0 * dt))
	else:
		arms.rotation.x = lerpf(arms.rotation.x, 0.0, 1.0 - exp(-10.0 * dt))
	# alternating swing: one arm forward while the other goes back
	swing_k = lerpf(swing_k, k, 1.0 - exp(-8.0 * dt))
	var ph := sin(bob * 0.5) * swing_k
	var step := sin(bob) * swing_k
	var dr := lerpf(9.0, 22.0, _run_k)
	if held != null and not is_instance_valid(held):
		held = null
		_mode = ""
		_swapped.clear()
		_start_blend(0.35)
	_pick_t += dt
	_blend = minf(_blend + dt / _blend_t, 1.0)
	if _act != "":
		_act_t += dt
		if _act == "sip" or _act == "puff":
			_go_on()
			if _act == "" and _cup_next:
				_cup_next = false
				drink_anim("cup")
			elif _act == "sip" and held != null and held.get_meta("item", "") == "long":
				_drain(held, sips_left(held) / SIPS)
		elif _act_t >= _act_len():
			_end_act()
			if _cup_next:
				_cup_next = false
				drink_anim("cup")
	if cig != null and _act != "puff" and int(cig.get_meta("sips", SIPS)) <= 0:
		_drop_cig()
	if not keys.has("kitchen"):
		key_away = false
	if _key_out() != (key_prop != null):
		_sync_key()
	if key_prop != null:
		_hold_key.tick(self, dt)
	if _mode == "bag":
		_hold_bag.tick(dt)
	_animate_phone(dt)
	_drag(dt)
	if _mode == "two":
		_place_two()
		if _ball != null:
			held.visible = false
	elif _ghost != null:
		_ghost_move(dt)
	var both := _mode == "two" or _ghost != null
	_wrist = move_toward(_wrist, 1.0 if both else 0.0, dt / 0.34)
	var at_table := _ball != null and is_instance_valid(_ball)
	if at_table and _act != "throw":
		_ball_k = move_toward(_ball_k, 1.0 if ball_wanted and _act in ["", "puff"] else 0.0, dt / 0.45)
	var act_side := -1 if _act == "puff" else 1
	for i in 2:
		var side := -1 if i == 0 else 1
		var a: Node3D = arm_l if side < 0 else arm_r
		var sgn := float(side) * ph
		var bp: Vector3 = a.get_meta("base_pos")
		var br: Vector3 = a.get_meta("base_rot")
		var smoking := side < 0 and cig != null
		var keyed := side < 0 and key_prop != null
		var tabled := at_table and side > 0
		var gripping := not tabled and (_mode == "two" or (_mode in ["one", "bag"] and side > 0) or smoking or keyed)
		var pose: Transform3D
		if tabled:
			pose = _table_pose()
		elif both and _two_bare:
			pose = _mirror(BELOW) if side > 0 else BELOW
		elif both:
			pose = _side_pose(side)
		elif _mode == "bag" and side > 0:
			pose = _hold_bag.pose(self, step, ph)
		elif side < 0 and _left_away:   # below the view (with its cigarette): the phone hand is up
			pose = BELOW
		elif keyed:
			pose = _hold_key.pose(self, step, ph)
		elif gripping:
			pose = _mirror(_xf(Vector3(0.17, -0.19, -0.4), 28, 14, -62)) if smoking else _xf(Vector3(0.21, -0.22, -0.42), 10, 16, -78)
		else:
			# forearm pivots about the elbow (local 0,0,0.7): keep the elbow fixed, swing the hand up/down
			var elbow := Vector3(0, 0, 0.7) * ARM_SCALE
			var rot := br + Vector3(deg_to_rad(sgn * dr), 0, 0)
			pose = Transform3D(Basis.from_euler(rot), bp + Basis.from_euler(br) * elbow - Basis.from_euler(rot) * elbow)
			pose.origin.y += 0.0025 * sin(idle_t * 1.7 + 0.9 * side)
			if at_table:   # the free hand stays clear of the cups
				pose.origin += Vector3(-0.07, -0.04, 0)
		if gripping and _mode != "two":   # the drink rides level: it lags a little behind the step
			pose.origin.y -= 0.007 * step
			pose.basis = Basis(Vector3.BACK, 0.02 * ph + 0.012 * sin(idle_t * 1.1)) * pose.basis
		if not both:   # else the item flinches, the hands stay on it
			pose.origin.y += flinch * 0.06
		if side > 0 and _left_away and not both:   # a little aside, so it and its drink stay clear of the phone
			pose.origin.x = maxf(pose.origin.x, 0.6 * tan(deg_to_rad(cam.fov * 0.5)))   # the hand about x 270 on screen
		if not both:
			pose.basis = pose.basis * Basis(Vector3.RIGHT, flinch * deg_to_rad(18.0))
		if side > 0 and not both:
			var pr := sin(press_t * PI)
			pose.origin += Vector3(0, -0.02, -0.07) * pr
			pose.basis = pose.basis * Basis(Vector3.RIGHT, -pr * deg_to_rad(8.0))
		if _blend < 1.0:
			var w := smoothstep(0.0, 1.0, _blend)
			pose = (_from[i] as Transform3D).interpolate_with(pose, w)
		if _lean_w > 0.0:
			pose = _lean_pose(side, pose)
		_shown[i] = pose
		if side == act_side and _act != "":
			pose = _act_pose(pose) if side > 0 else _mirror(_act_pose(_mirror(pose)))
		a.transform = Transform3D(pose.basis.orthonormalized().scaled_local(Vector3.ONE * ARM_SCALE), pose.origin)
		_bend_wrist(a, pose, side)
		var led := _lean_w > 0.5 and _leads() and not (side < 0 and _left_away) and not smoking and not keyed
		if led and (side < 0 or float(leaning.get("arm_over")) < 0.4):   # the forearm goes to the elbow, not straight on behind the hand
			var over: float = leaning.get("arm_over")
			var e := (cam.global_transform * arms.transform).affine_inverse() * (global_transform * Vector3(lerpf(0.22, 0.42, over) * side, lerpf(1.18, 0.86, over) + cam.position.y - EYE.y, lerpf(0.08, -0.20, over)))
			(a.get_meta("fore") as Node3D).basis = Basis(Quaternion().slerp(Quaternion(Vector3.BACK, (pose.basis.orthonormalized().inverse() * (e - pose.origin)).normalized()), 0.85 * smoothstep(0.5, 1.0, _lean_w))).scaled_local(Vector3(1, 1, clampf(((e - pose.origin).length() + 0.3) / (0.7 * ARM_SCALE), 1.0, 1.8)))   # (its end stays out of view)
		var fingers: Array = a.get_meta("fingers")
		var grip := Grips.hand(_two_kind, side, _two_size) if both else {}
		var wrap: bool = side > 0 and ((_mode in ["one", "bag"] and not tabled) or _act in ["cup", "shot"]) or keyed or led and _act == ""
		var own: Dictionary = _hold_key.fingers(self) if keyed else (_hold_bag.fingers() if _mode == "bag" and side > 0 and _act in ["", "puff"] and not tabled else {})
		if not own.is_empty():
			wrap = own.wrap
		var pinch: bool = tabled and (_act == "throw" and _act_t < _release_t() or _act in ["", "puff"] and _ball_k > 0.5)
		if side > 0:
			(a.get_meta("pinch") as Node3D).visible = pinch
		if side > 0 and _act == "knock":
			wrap = false
		if _blend > 0.4 or _act != "" or tabled or led:
			var thumbs: Array = a.get_meta("thumbs")
			var hooked := both and not wrap and not pinch
			(thumbs[0] as Node3D).visible = not wrap and not pinch and not hooked
			(thumbs[1] as Node3D).visible = wrap
			var hooks: Array = a.get_meta("hooks")
			for h in hooks.size():
				(hooks[h] as Node3D).visible = hooked and h == int(_two_kind == "receiver")
		for j in fingers.size():
			var f: Node3D = fingers[j]
			var curl := -0.22 - 0.05 * j + sin(idle_t * 1.3 + float(f.get_meta("ph"))) * 0.04   # relaxed, half open
			var tip := -0.30 - 0.05 * j
			if side > 0 and _act == "knock":   # a fist
				curl = -1.25
				tip = -1.3
			elif pinch:   # index and middle on the ball, the others folded in
				curl = [-0.25, -0.36, -0.75, -0.85][j]
				tip = [-0.25, -0.3, -0.9, -1.0][j]
			elif not own.is_empty():
				curl = own.curl[j]
				tip = own.tip[j]
			elif wrap:   # around the glass
				curl = -0.78 - 0.03 * j
				tip = -0.95
			elif both:
				curl = float(grip.curl[j]) * lerpf(1.0, grip.open_curl, _two_open)
				tip = lerpf(grip.tip[j], grip.open_tip, _two_open) if grip.open_tip != 0.0 else float(grip.tip[j])
			elif gripping:   # the cigarette sits between index and middle, the others are folded in
				curl = 0.12 if j < 2 else -0.95
				tip = 0.05 if j < 2 else -1.1
			elif side > 0 and _act == "throw":   # let go: fingers open
				curl = 0.05 - 0.1 * j
				tip = 0.0
			var fk := 1.0 - exp(-(24.0 if both else 14.0) * dt)
			f.rotation.x = lerpf(f.rotation.x, curl, fk)
			var t: Node3D = f.get_meta("tip")
			t.rotation.x = lerpf(t.rotation.x, tip, fk)
	_place_item()
	_lean_depth(_leads() and float(leaning.get("arm_over")) > 0.6 and _lean_w > 0.5)
	if at_table:
		_ball.visible = _ball_k > 0.5
	if _act == "throw" and _on_release.is_valid() and _act_t >= _release_t():
		_release_ball()

func _release_ball() -> void:
	var cb := _on_release
	_on_release = Callable()
	var from := cam.to_global(Vector3(0.16, -0.12, -0.35))
	if _ball != null and is_instance_valid(_ball):
		from = _ball.global_position
		_ball.visible = false
	_ball_k = 0.0
	cb.call(from)

# Right-hand pose that puts the ball at `at` (camera space).
static func _ball_pose(at: Vector3, pitch: float, yaw: float, roll: float) -> Transform3D:
	var t := _xf(Vector3.ZERO, pitch, yaw, roll)
	t.origin = at - t.basis * BALL_GRIP * ARM_SCALE
	return t

# At the table: resting low on the right, or holding the ball up (with a slight sway).
func _table_pose() -> Transform3D:
	var rest := _ball_pose(Vector3(0.25, -0.23, -0.42), 12, 24, -70)
	var sway3 := Vector3(sin(idle_t * 1.1) * 0.004, sin(idle_t * 1.9) * 0.003, 0)
	var hold := _ball_pose(Vector3(0.175, -0.135, -0.40) + sway3, 26, 24, -66)
	var pose := rest.interpolate_with(hold, smoothstep(0.0, 1.0, _ball_k))
	pose.origin += Vector3(0.02, -0.16, 0.02) * sin(_ball_k * PI)   # down out of view for the next one
	return pose

# Trick shot arm: [time, pose] keys, starting from and returning to `from`.
func _trick_pose(from: Transform3D, t: float) -> Transform3D:
	var keys_: Array
	if _trick == "fade":   # loads by the face, then one arm high; the wrist snaps over
		keys_ = [[0.0, from], [0.25, _ball_pose(Vector3(0.19, -0.03, -0.38), 38, 18, -55)],
			[0.55, _ball_pose(Vector3(0.11, 0.13, -0.45), 58, 8, -35)],
			[0.75, _ball_pose(Vector3(0.09, 0.11, -0.56), 8, 6, -35)], [1.1, from]]
	else:   # underhand: down below the view, then a long scoop upwards
		keys_ = [[0.0, from], [0.3, _ball_pose(Vector3(0.17, -0.3, -0.36), -5, 20, -150)],
			[0.6, _ball_pose(Vector3(0.12, -0.05, -0.55), 40, 12, -160)],
			[0.82, _ball_pose(Vector3(0.1, 0.12, -0.52), 70, 8, -165)], [1.15, from]]
	for i in range(1, keys_.size()):
		if t <= float(keys_[i][0]):
			var u := smoothstep(float(keys_[i - 1][0]), float(keys_[i][0]), t)
			return (keys_[i - 1][1] as Transform3D).interpolate_with(keys_[i][1], u)
	return from

# ---------- hand poses (camera space, arm transforms without their scale) ----------

static func _xf(pos: Vector3, pitch: float, yaw: float, roll: float) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), deg_to_rad(roll))), pos)

# Right-hand transform <-> the same thing for the left hand.
static func _mirror(t: Transform3D) -> Transform3D:
	var m := Basis.from_scale(Vector3(-1, 1, 1))
	return Transform3D(m * t.basis * m, m * t.origin)

func _start_blend(t: float) -> void:
	_ghost_end()
	_from = _shown.duplicate()
	_blend = 0.0
	_blend_t = t

# ---------- both hands on one thing ----------

# The weight trails behind when the view turns or the player goes up and down.
func _drag(dt: float) -> void:
	var now := cam.global_transform
	var at := Vector3(0, -0.35, -0.7)
	var d := now.basis.inverse() * (_lag_cam.basis * at - now.basis * at + Vector3(0, (_lag_cam.origin.y - now.origin.y) * 0.8, 0))
	_lag_cam = now
	if d.length() < 0.3:   # else teleported
		_lag += d * 0.13
	_lag_v += (-_lag * 150.0 - _lag_v * 14.0) * dt
	_lag = (_lag + _lag_v * dt).limit_length(0.05)

# Frame of the item in both hands: stands -> hands close -> up into the carry, where it hangs a little behind the view.
func _place_two() -> void:
	var pitch := cam.rotation.x
	var tilt := Basis.from_euler(Vector3(clampf(-pitch * 0.25, -0.15, 0.3) - _lag.y * 1.2, _lag.x * 0.8, -_lag.x * 1.6))
	var rest := Grips.carry(_two_kind, _two_size)
	var carry := Transform3D(tilt * rest.basis, rest.origin + _lag + Vector3(0, clampf(-pitch * 0.05, -0.04, 0.03) - flinch * 0.05, 0))
	var closed := TWO_REACH + TWO_CLOSE
	if _pick_t >= closed + TWO_LIFT:
		_two = carry
		_two_open = 0.0
	else:
		var grab := _within_reach(_pick_from) if _pick_seen else Transform3D(Basis(), rest.origin + Vector3(0, -0.4, 0.05))
		if _pick_t < TWO_REACH and _pick_seen:
			var stands := (cam.global_transform * arms.transform).affine_inverse() * _pick_from
			grab = stands.interpolate_with(grab, smoothstep(0.0, TWO_REACH, _pick_t))
		_two_open = 1.0 - smoothstep(TWO_REACH, closed, _pick_t)
		_two = grab.interpolate_with(carry, smoothstep(closed, closed + TWO_LIFT, _pick_t))
	held.transform = arms.transform * _two * Transform3D(Basis(Vector3.UP, _two_yaw), Vector3.ZERO)

# World frame -> arms space, moved to where the hands can get at it and see it.
func _within_reach(world: Transform3D) -> Transform3D:
	var at := (cam.global_transform * arms.transform).affine_inverse() * world.origin
	return Transform3D(Basis(Vector3.RIGHT, clampf(-cam.rotation.x * 0.5, -0.2, 0.45)),
		at.clamp(Vector3(-0.25, -0.62, -0.88), Vector3(0.25, -0.12, -0.7)))

# take(): the thing is already back with its owner; a picture of it goes down to where the player is aiming, then the hands let go.
func _ghost_start(n: Node3D) -> void:
	if n == null or not is_instance_valid(n) or not n.visible or not _arms_shown or not is_inside_tree():
		return
	_ghost = Node3D.new()
	for r: Array in _swapped:
		if not is_instance_valid(r[0]) or not (r[0] as MeshInstance3D).is_visible_in_tree():
			continue
		var mi: MeshInstance3D = r[0]
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		c.material_override = mi.material_override
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.get_surface_override_material_count():
			c.set_surface_override_material(i, mi.get_surface_override_material(i))
		_ghost.add_child(c)
		c.transform = n.global_transform.affine_inverse() * mi.global_transform
	cam.add_child(_ghost)
	_ghost.transform = n.transform
	_ghost_real = n
	_ghost_t = 0.0
	_ghost_from = _two
	if _pick_t >= TWO_REACH:   # the hands are on it and stay there
		_blend = 1.0
	var at := _aim_point()
	if at == Vector3.INF:   # nowhere in particular: down out of the view
		_ghost_to = Transform3D()
	else:
		_ghost_to = Transform3D(global_basis.orthonormalized(), at - Vector3(0, _two_box.size.y * 0.5, 0))

func _ghost_move(dt: float) -> void:
	_ghost_t += dt
	var to := Transform3D(Basis(), _ghost_from.origin + Vector3(0, -0.45, 0.05))
	if _ghost_to != Transform3D():
		to = _within_reach(_ghost_to)
	_two = _ghost_from.interpolate_with(to, smoothstep(0.0, TWO_REACH, _ghost_t))
	_two_open = smoothstep(TWO_REACH, TWO_REACH + TWO_CLOSE, _ghost_t)
	_ghost.transform = arms.transform * _two * Transform3D(Basis(Vector3.UP, _two_yaw), Vector3.ZERO)
	_ghost.visible = _arms_shown
	if _ghost_t >= TWO_REACH + TWO_CLOSE:
		_start_blend(0.4)

func _ghost_end() -> void:
	if _ghost == null:
		return
	_ghost.queue_free()
	_ghost = null
	if is_instance_valid(_ghost_real):
		_ghost_real.visible = true
	_ghost_real = null

# The hand on its side of the item in both hands: fixed to its frame, so it cannot slip (carry_grips.gd).
func _side_pose(side: int) -> Transform3D:
	var g := Grips.hand(_two_kind, side, _two_size)
	var z: Vector3 = -(g.dir as Vector3)
	var x := (g.back as Vector3).cross(z).normalized()
	var b := Basis(x, z.cross(x), z)
	return _two * Transform3D(b, (g.on as Vector3) - b * (g.at as Vector3) * ARM_SCALE + (g.off as Vector3) * _two_open)

# Turns the forearm in the wrist towards the elbow while both hands carry; a ball in the joint closes the bend.
func _bend_wrist(a: Node3D, pose: Transform3D, side: int) -> void:
	var fore: Node3D = a.get_meta("fore")
	(a.get_meta("ball") as Node3D).visible = _wrist > 0.0
	if _wrist <= 0.0:
		fore.basis = Basis()
		return
	var elbow: Vector3 = Grips.hand(_two_kind, side, _two_size).elbow
	elbow += (_two.origin - Grips.carry(_two_kind, _two_size).origin) * 0.6   # reaching: the elbows come along
	var to := (pose.basis.inverse() * (elbow - pose.origin)).normalized()
	fore.basis = Basis(Quaternion().slerp(Quaternion(Vector3.BACK, to), smoothstep(0.0, 1.0, _wrist)))

# Where the one-hand item / cup goes for the hand pose `arm` (camera space, without the bob).
func _item_in_hand(arm: Transform3D, n: Node3D, kind: String) -> Transform3D:
	var smoke := kind == "cig"
	var box := _bounds(n) if kind == "cup" else _bbox
	var basis := arm.basis * (BASIS_CIG if smoke else BASIS_GLASS)
	var at := arm * ((GRIP_CIG if smoke else GRIP_GLASS) * ARM_SCALE)
	var grip := Vector3(0, 0, CIG_GRIP if smoke else -0.012)   # point of the item that sits in the hand
	if not smoke:
		var up := box.size.y * 0.5 if kind in ["cup", "shot"] else (0.09 if kind == "beer" else 0.08)
		grip = Vector3(box.get_center().x, box.position.y + up, box.get_center().z)
		if kind == "long":
			grip = Vector3(0, up, 0)   # the straw makes the box lopsided
	var s := 1.3 if smoke else 1.0
	return Transform3D(basis.scaled_local(Vector3.ONE * s), at - basis * grip * s)

func _place_item() -> void:
	if _mode == "one" and held != null:
		var arm: Transform3D = _shown[1]
		if _act == "sip":
			arm = _act_pose(arm)
		var xf := _item_in_hand(arm, held, held.get_meta("item"))
		held.transform = arms.transform * xf
		held.visible = _arms_shown and _ball == null and not _act in ["throw", "cup", "shot", "knock"]
	if _mode == "bag" and held != null:   # hangs by its knot from the hand
		held.transform = arms.transform * _hold_bag.place(self, _shown[1])
		held.visible = _arms_shown and _ball == null and not _act in ["cup", "shot", "knock"]
	if cig != null:
		var arm := _mirror(_shown[0])
		if _act == "puff":
			arm = _act_pose(arm)
		cig.transform = arms.transform * _mirror(_item_in_hand(arm, cig, "cig"))
		var left := sips_left(cig)
		Character.burn(cig, left / SIPS, CIG_STUB)
		var ember := cig.get_node_or_null("ember") as Node3D
		if ember != null:
			ember.visible = true
			var hot := sin(clampf(1.0 - (_gulp_at - _act_t) / DRAG, 0.0, 1.0) * PI) if _act == "puff" and _gulp_at < INF else 0.0
			ember.scale = Vector3.ONE * (0.75 + hot * 0.2)   # as thick as the cigarette, a little more while it glows
	if key_prop != null:
		key_prop.visible = _arms_shown and not key_hidden()
		key_prop.transform = arms.transform * _hold_key.place(self, _shown[0])
	if _act in ["cup", "shot"] and _cup != null:
		var size := _cup.scale
		var xf := _item_in_hand(_act_pose(_shown[1]), _cup, "cup")
		_cup.transform = arms.transform * xf.scaled_local(size)

# Right arm (the left one mirrors it for a puff) during a one-shot, starting from and returning to `from`.
func _act_pose(from: Transform3D) -> Transform3D:
	var t := _act_t
	if _act == "throw" and _trick != "":
		return _trick_pose(from, t)
	if _act == "throw":
		var back := _ball_pose(Vector3(0.20, -0.10, -0.33), 55, 22, -58)   # wrist cocked
		var flick := _ball_pose(Vector3(0.12, -0.075, -0.49), 14, 12, -52)
		var through := _ball_pose(Vector3(0.11, -0.14, -0.55), -12, 10, -48)
		if t < 0.17:
			return from.interpolate_with(back, smoothstep(0.0, 0.17, t))
		if t < RELEASE_T:
			return back.interpolate_with(flick, smoothstep(0.17, RELEASE_T, t))
		if t < 0.37:
			return flick.interpolate_with(through, smoothstep(RELEASE_T, 0.37, t))
		return through.interpolate_with(from, smoothstep(0.37, 0.6, t))
	var dur: float = _act_len()
	if _act == "knock":
		var fist := _xf(Vector3(0.13, -0.13, -0.46), 62, 10, -75)
		fist.origin.z -= 0.07 * maxf(0.0, sin(clampf((t - 0.25) / 0.66, 0.0, 1.0) * TAU * 3.0))
		return from.interpolate_with(fist, smoothstep(0.0, 0.25, t) * smoothstep(0.0, 0.2, dur - t))
	if _act == "shot":   # toast forward, then tip it back
		var toast := _xf(Vector3(0.12, -0.13, -0.52), 12, 12, -78)
		var up := toast.interpolate_with(_mouth_pose(smoothstep(0.85, 1.25, t)), smoothstep(0.6, 0.95, t))
		return from.interpolate_with(up, smoothstep(0.0, 0.3, t) * smoothstep(0.0, 0.3, dur - t))
	var w := smoothstep(0.0, 0.45, t) * smoothstep(0.0, 0.4, dur - t)
	var tip := smoothstep(0.3, dur - 0.45, t)
	if _act == "sip" and held != null:   # further with every swallow
		tip = lerpf(0.3, 1.0, 1.0 - sips_left(held) / SIPS)
	var mouth := _mouth_pose(tip)
	if _act == "puff":   # between two drags it goes a little away: half way to where it rests
		var since := t - _gulp_t
		mouth = mouth.interpolate_with(from, 0.55 * smoothstep(0.0, 0.3, since) * smoothstep(0.0, 0.3, AWAY - since))
	return from.interpolate_with(mouth, w)

# tip: 0 -> 1 while drinking, the glass tips up further.
func _mouth_pose(tip: float) -> Transform3D:
	var hint := Vector3(0.55, -0.83, 0.05)   # where the forearm points (down out of the view, clear of the crosshair)
	if _act == "puff":
		var out := Vector3(0.75, 0.65, -0.15).normalized()   # ember out and up, across the view: its length can be read
		var z := (hint - out * hint.dot(out)).normalized()
		var b := Basis(out.cross(z), out, z)
		var filter := GRIP_CIG + Vector3(0, -0.03, 0)
		return Transform3D(b, Vector3(0.05, -0.11, -0.3) - b * filter * ARM_SCALE)
	var up := Vector3(0.05, lerpf(-0.12, -0.5, tip), 0.89).normalized()   # base of the glass to its mouth
	var z2 := (hint - up * hint.dot(up)).normalized()
	var x := -up
	var b2 := Basis(x, z2.cross(x), z2)
	var rise := 0.08   # grip to the rim
	if _act == "sip" and held != null:
		rise = 0.15 if held.get_meta("item") == "beer" else 0.08
	elif _cup != null:
		rise = 0.06
	var grip := Vector3(0.05, -0.18, -0.25) - up * rise
	return Transform3D(b2, grip - b2 * GRIP_GLASS * ARM_SCALE)

# ---------- co-op: calls of the host (Net.do, from friend.gd) ----------

func net_do(method: String, args: Array) -> void:
	match method:
		"hold", "hold_two_handed":
			if held == null or not is_instance_valid(held) or str((args[0].metas as Dictionary).get("item", "")) == "cig":
				var Friend: Script = load("res://scripts/net/friend.gd")
				var n: Node3D = Friend.unpack(args[0])
				if method == "hold":
					hold(n, args[1], args[2])
				else:
					hold_two_handed(n, args[1])
		"take":
			var n := take()
			if n != null and is_instance_valid(n):
				n.queue_free()
		"drop_cig":
			_drop_cig()
		"teleport":
			global_position = args[0]
			velocity = Vector3.ZERO
			if is_finite(float(args[1])):
				rotation.y = args[1]
		"net_set":
			if str(args[0]) in ["frozen", "pinned", "lean_lock", "lean_to"]:
				set(str(args[0]), args[1])
		_:
			callv(method, args)
