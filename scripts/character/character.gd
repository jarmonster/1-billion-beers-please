# Early-2000s (late PS1 / early PS2) low-poly character with one base body. Limbs and torso are lofted
# 8-10-sided rings with smooth (Gouraud) normals; the head is sculpted, with a nose and ears.
# Rigid parts hang on joint pivots (no skinning). Clothes, face and hair are painted per texel by
# shaders/psx_char.gdshader from the rest-pose position. The template (scripts/character/templates.gd)
# sets what the character wears and how they are built.
#
# The rig is pelvis -> hips -> knees -> ankles, and pelvis -> spine -> neck / shoulders -> elbows.
# - Legs use 2-bone IK to foot targets, so feet stay planted and never slide. The ankles keep the
#   soles level.
# - Gaits (idle / walk / run) blend by speed. The stride follows the real speed.
# - Actions (pick up, cheers, put down) are keyframed pelvis/spine poses with arm IK.
# The body is a CharacterBody3D with a capsule, so characters collide with each other, the player
# and the world. The model faces +z, with its feet at the body origin.
class_name Character
extends CharacterBody3D

signal action_finished(action: String)

const SHADER = preload("res://shaders/psx_char.gdshader")
const Games = preload("res://scripts/props/games.gd")   # party cup size
const Faces = preload("res://scripts/character/faces.gd")
const Hair = preload("res://scripts/character/hair.gd")
const Grip = preload("res://scripts/character/grip.gd")   # the fist round a drink, and where it is held
const Smoke = preload("res://scripts/character/smoke.gd")
const JobProps = preload("res://scripts/props/jobs.gd")   # drink colours
const LAYER := 1 << 12
const LIP := Vector3(0.0, 1.645, 0.095)     # mouth (model space, head upright)
const THROW_T := 0.44                       # throw_ball: the ball leaves the hand
const CUP_T := 0.5                          # drink_cup: the cup appears / is removed
const CUP_END_T := 1.98
const CIG_OFF := Vector3(-0.012, -0.055, 0.012)  # left palm -> between the fingers, in the forearm's frame
# part ids, passed to the shader in UV.x (must match the shader's constants)
enum { HEAD, HAIR, NECK, TORSO, UPPER_ARM, FOREARM, HAND, THIGH, SHIN, SHOE, SKIN, HAT, SKIRT }
# [y, rx, rz, centre z]
const HEAD_RINGS := [[1.583, 0.026, 0.028, 0.050], [1.598, 0.046, 0.052, 0.032], [1.620, 0.060, 0.076, 0.014],
	[1.645, 0.067, 0.088, 0.005], [1.675, 0.0735, 0.094, 0.0], [1.705, 0.0755, 0.094, -0.004], [1.735, 0.077, 0.0985, -0.004],
	[1.775, 0.078, 0.099, -0.008], [1.815, 0.068, 0.088, -0.012], [1.843, 0.048, 0.062, -0.014], [1.858, 0.020, 0.026, -0.014]]
# tops by top_style: [hem y, short sleeve length along the upper arm (0 = long), sleeve width, looseness 0 fitted .. 1 boxy]
const TOPS := [[0.915, 0.60, 1.12, 0.7], [0.88, 0.0, 1.05, 0.5], [0.955, 0.0, 1.0, 0.25], [0.93, 0.0, 1.12, 0.7], [0.925, 0.0, 1.2, 1.0],
	[0.89, 0.0, 1.08, 0.7], [0.885, 0.62, 1.2, 1.0], [0.92, 0.52, 1.08, 0.5], [0.895, 0.72, 1.28, 1.1], [0.95, -1.0, 1.0, 0.1],
	[1.10, 0.34, 1.0, 0.0], [0.93, 0.0, 1.06, 1.5], [0.915, 0.58, 1.14, 0.7]]
# trousers by leg_style: width at [thigh, knee, hem], height of the hem
const LEGS := [[1.07, 1.12, 1.18, 0.045], [1.07, 1.20, 1.32, 0.036], [1.10, 1.22, 1.20, 0.045], [1.14, 1.32, 1.36, 0.035],
	[1.24, 1.62, 1.82, 0.020], [1.0, 0.98, 1.62, 0.024], [0.88, 0.86, 0.66, 0.06], [1.22, 1.46, 0.70, 0.06]]
const NO_UNIFORM := ["build", "belly", "height", "height_m", "name", "_cast"]   # template keys that only shape the mesh
const SHOE_SHAPE := [Vector2(1, -1), Vector2(1, 0.2), Vector2(0.55, 1), Vector2(-0.55, 1), Vector2(-1, 0.2), Vector2(-1, -1)]
# joint rest positions (model space)
const PELVIS_AT := Vector3(0, 0.95, 0)
const SPINE_AT := Vector3(0, 1.02, 0)
const NECK_AT := Vector3(0, 1.53, -0.006)
const NECK_POS := Vector3(0, 1.488, 0.004)   # where the neck joint really sits: the head is painted and modelled
const HEAD_S := Vector3(1.13, 1.05, 1.08)     # around NECK_AT, then sunk between the shoulders and scaled up a little
const ANKLE_Y := 0.075

const WALK_SPEED := 1.1
const RUN_SPEED := 3.2
const ACCEL := 8.0
# speed, cycle (s), stance fraction, foot lift, hip height, pelvis bob, lean, arm swing, elbow, hip yaw
const GAITS := [
	[0.0, 1.0, 0.6, 0.0, 0.925, 0.0, 0.0, 0.0, -0.2, 0.0],
	[WALK_SPEED, 1.0, 0.58, 0.045, 0.884, 0.022, 0.04, 0.38, -0.24, 0.10],
	[RUN_SPEED, 0.68, 0.3, 0.17, 0.84, -0.03, 0.22, 0.62, -1.3, 0.14],
]
# actions: right hand reaches the object at PICK on the floor (model space; the character's right is -x)
const PICK := Vector3(-0.15, 0.0, 0.36)
const HOLD := Vector3(-0.19, 1.08, 0.29) # palm while carrying
const RAISE := Vector3(-0.20, 1.44, 0.47) # palm while toasting
const CLINK_Y := 1.36                    # where two glasses meet (times the height of the two)
const SIP_AT := Vector3(-0.14, 1.50, 0.30) # palm on its way to the mouth
const GRIP_T := 0.85                     # pickup: the hand closes at this time
const RELEASE_T := 0.8                   # putdown: the hand opens at this time

var mat := ShaderMaterial.new()
var model := Node3D.new()   # scaled by the template height; everything visual hangs here
var joints := {}            # pelvis, spine, neck, shoulder_l, elbow_l, hip_l, knee_l, ankle_l (+ _r)
var move_dir := Vector3.ZERO   # desired horizontal velocity, world m/s
var anim_speed := -1.0         # >= 0: play the gait at this speed in place (treadmill)
var held: Node3D:              # a drink is wrapped in the right fist (_wrap)
	set(v):
		held = v
		if _hand != null and v != null and _kind_of(v) != "":   # at once: extras.gd bakes the hand as it is now
			_gkind = _kind_of(v)
			_gclosed = true
			_dress_hand()
var table_top := 0.76          # drink_cup: height of the table above the feet
# Caller-driven looping pose, refreshed every frame while non-empty (unclog minigame: two-handed plunging).
# Keys, all required: "hip" (height), "pz", "sp" (spine pitch), "np" (neck pitch), "ny" (neck yaw), "nz" (neck roll),
# "l"/"r" palm targets and "fl"/"fr" foot offsets (model space). An action overrides it.
var pose := {}

var _rest := {}             # per side: S, E, P (palm), H, K, A rest positions (model space)
var _lx := 0.092
var _t := 0.0
var _v := 0.0               # smoothed model-space speed driving the gait
var _phase := 0.0
var _action := ""
var _at := 0.0
var _pending: Node3D
var _grab_at := PICK      # model-space floor point the hand reaches for
var _neck_y := 0.0
var _feet := [Vector3.ZERO, Vector3.ZERO]
var _feet_from := [Vector3.ZERO, Vector3.ZERO]
# crowd API state
signal punch_landed(target: Node3D)
signal ball_released(from: Vector3)   # throw_ball: the ball leaves the hand here
var held_l: Node3D             # left-hand item (cigarette)
var at_mouth := false          # a player who holds the button (friend.gd wear): the drink stays up, drag follows drag
var talking := false
var dance_level := 0
var cheer_move := ""           # a fixed MOVES entry instead of the dance sets (set_cheer)
var tempo := 1.0               # own speed of the dance / cheer beat
var _grab_kind := ""
var _put_at := Vector3.INF
var _punch_target: Node3D
var _tilt := 0.0              # held-item tilt (drink)
var _fx := {}                 # one-shot effects already fired in the current action
var _lighter: Node3D
var _hand: MeshInstance3D     # the right one, on its own joint "hand_r" (the wrist)
var _flat: ArrayMesh          # ... open and empty
var _size := 1.0              # of the hands
var _gkind := ""              # what the right hand is shaped for ("" = nothing) ...
var _gclosed := false         # ... and has hold of
var _gh := 0.0                # ... at this height above its base (metres)
var _gax := Vector3.ZERO      # ... whose axis is there (hand space, times _size)
var _gfix := Vector3.ZERO     # what the arm does for the turned wrist, kept from frame to frame
var _gw := 0.0                # 0 hand in line with the arm .. 1 turned the way the thing needs it
var _meet := Vector3.INF      # cheers: where the glasses touch (world)
var _take_kind := "beer"      # take: what is being handed over
var _prop: Node3D             # ping-pong ball or party cup that only exists during throw / drink_cup
var _stowed: Node3D           # held item hidden while the hand does something else
var _tw := 0.0                # overlay weights (smoothed)
var _dw := 0.0
var _dlf := 1.0               # continuous dance level
var _cw := 0.0                # left forearm-up (cigarette) weight
var _boff := 0.0              # per-character beat offset
var _style := 0               # per-character variation of the idle stance and the order of dance moves
var phrases := 0              # > 0: dance only this many different phrases, so the dance loops (extras.gd bakes it)
var _lod_dt := 0.0
var _lod_n := 0
var _lv := Vector2i(1, 1)      # dance level of the last and the present phrase
var _lv_ph := 0.0
var _iw := 1.0                # weight of the idle stance (fades in after an action)
var _sw := [0.0, 0.0]         # elbow swivel of the arm IK, left / right
var _snap := []               # joint pose at the start of a cross-fade
var _snap_w := 0.0            # 1 -> 0 over _snap_t
var _snap_t := 0.2
var _g_t := 3.0               # talk gesture: countdown, progress (< 0 idle), kind, hand
var _g_u := -1.0
var _g_kind := 0
var _g_hand := 1
var _smoke_mat: StandardMaterial3D
const GRAB_T := 0.6
const PUNCH_T := 0.35
const LIGHT_T := 0.5                   # light_up: the cigarette appears in the left hand
const CIG_HOLD := Vector3(0.19, 1.24, 0.29)   # left palm while smoking idle (forearm up, loose)
const MOUTH_L := Vector3(0.045, 1.572, 0.145)   # left palm with the cigarette at the lips
# extra keyframe fields (7th key element, optional dict): spine yaw/roll, neck yaw/roll, pelvis x/roll/yaw, left-hand
# weight ("l" = left palm target), foot offsets fl/fr, tilt of the held item about the model's x axis, elbows raised
# outward (right "el", left "ll", radians)
const EX0 := {"sy": 0.0, "sz": 0.0, "ny": 0.0, "nz": 0.0, "px": 0.0, "pr": 0.0, "py": 0.0, "lw": 0.0, "tilt": 0.0, "lip": 0.0, "meet": 0.0, "gap": 0.0, "el": 0.25, "ll": 0.25,
	"pp": 0.0, "fp": 0.0, "shr": 0.0}   # pp: pelvis pitch, fp: foot pitch, shr: shoulders raised (m)
const BPS := 2.0                       # beats per second (120 BPM)
const IDLE_W := 0.45                   # base frequency of the idle: everything in it is a multiple (extras.gd loops it)
const SIDES: Array[String] = ["l", "r"]
const HIPS := ["hip_l", "hip_r"]
const KNEES := ["knee_l", "knee_r"]
const ANKLES := ["ankle_l", "ankle_r"]
const SHOULDERS := ["shoulder_l", "shoulder_r"]
const ELBOWS := ["elbow_l", "elbow_r"]
const FADE := ["pelvis", "spine", "neck", "shoulder_l", "elbow_l", "shoulder_r", "elbow_r"]
const LOD_DIST := 8.0                  # metres
const PHRASE := 8.0                    # beats per dance move

# Dance moves: one value per beat, reached exactly on the beat (tables repeat; 2, 4 or 8 long). Model space, +x = the
# dancer's left. px/pz pelvis shift, pr/py pelvis roll/yaw, sp/sy/sz spine, np/ny/nz neck, dip = extra crouch,
# fl/fr foot offsets, al/ar palm targets (absent = arms hang), pl/pr_ = pump height of a palm on every beat, b = bounce.
const MOVES := {
	"groove": {"px": [0.05, -0.05], "pr": [0.07, -0.07], "sz": [-0.09, 0.09], "sy": [0.10, -0.10], "pz": [0.015, 0.015],
		"al": [Vector3(0.25, 1.08, 0.27), Vector3(0.27, 1.02, 0.20)], "ar": [Vector3(-0.27, 1.02, 0.20), Vector3(-0.25, 1.08, 0.27)],
		"fl": [Vector3(0.03, 0, 0.03)], "fr": [Vector3(-0.03, 0, -0.02)]},
	"two_step": {"px": [0.04, 0.13, -0.04, -0.13], "pr": [0.04, 0.05, -0.04, -0.05], "sz": [-0.05, -0.08, 0.05, 0.08],
		"sy": [-0.1, 0.22, 0.1, -0.22], "py": [0.08, 0.12, -0.08, -0.12],
		"fl": [Vector3(0.15, 0, 0), Vector3(0.15, 0, 0), Vector3(0.15, 0, 0), Vector3(-0.09, 0, 0.03)],
		"fr": [Vector3(-0.15, 0, 0), Vector3(0.09, 0, 0.03), Vector3(-0.15, 0, 0), Vector3(-0.15, 0, 0)],
		"al": [Vector3(0.26, 1.02, 0.20), Vector3(0.38, 1.16, 0.20), Vector3(0.26, 1.02, 0.22), Vector3(0.10, 1.12, 0.34)],
		"ar": [Vector3(-0.26, 1.02, 0.22), Vector3(-0.10, 1.12, 0.34), Vector3(-0.26, 1.02, 0.20), Vector3(-0.38, 1.16, 0.20)]},
	"clap": {"px": [0.04, 0.13, -0.04, -0.13], "pr": [0.04, 0.06, -0.04, -0.06], "sz": [-0.05, -0.10, 0.05, 0.10],
		"sy": [0.0, 0.18, 0.0, -0.18], "nz": [0.0, 0.08, 0.0, -0.08],
		"fl": [Vector3(0.16, 0, 0), Vector3(0.16, 0, 0), Vector3(0.16, 0, 0), Vector3(-0.09, 0, 0.03)],
		"fr": [Vector3(-0.16, 0, 0), Vector3(0.09, 0, 0.03), Vector3(-0.16, 0, 0), Vector3(-0.16, 0, 0)],
		"al": [Vector3(0.36, 1.20, 0.24), Vector3(0.12, 1.36, 0.34), Vector3(0.36, 1.20, 0.24), Vector3(-0.055, 1.36, 0.34)],
		"ar": [Vector3(-0.36, 1.20, 0.24), Vector3(0.055, 1.35, 0.34), Vector3(-0.36, 1.20, 0.24), Vector3(-0.12, 1.35, 0.34)]},
	"twist": {"py": [0.42, -0.42], "sy": [-0.75, 0.75], "dip": [0.03, 0.05, 0.08, 0.05], "pr": [0.05, -0.05], "ny": [0.25, -0.25],
		"fl": [Vector3(0.05, 0, 0.04)], "fr": [Vector3(-0.05, 0, -0.03)], "b": 0.4, "px": [0.02, -0.02],
		"al": [Vector3(0.24, 1.16, 0.33), Vector3(0.33, 1.12, 0.08)], "ar": [Vector3(-0.33, 1.12, 0.08), Vector3(-0.24, 1.16, 0.33)]},
	"pump": {"px": [0.05, -0.05], "pr": [0.06, -0.06], "sz": [-0.04, 0.04], "sp": [-0.04, -0.04], "np": [-0.12, -0.12],
		"sy": [0.2, 0.2, 0.2, 0.2, -0.2, -0.2, -0.2, -0.2],
		"fl": [Vector3(0.07, 0, 0.05)], "fr": [Vector3(-0.07, 0, -0.03)],
		"ar": [Vector3(-0.24, 1.70, 0.17), Vector3(-0.24, 1.70, 0.17), Vector3(-0.24, 1.70, 0.17), Vector3(-0.24, 1.70, 0.17),
			Vector3(-0.25, 1.10, 0.27), Vector3(-0.27, 1.04, 0.22), Vector3(-0.25, 1.10, 0.27), Vector3(-0.27, 1.04, 0.22)],
		"al": [Vector3(0.25, 1.10, 0.27), Vector3(0.27, 1.04, 0.22), Vector3(0.25, 1.10, 0.27), Vector3(0.27, 1.04, 0.22),
			Vector3(0.24, 1.70, 0.17), Vector3(0.24, 1.70, 0.17), Vector3(0.24, 1.70, 0.17), Vector3(0.24, 1.70, 0.17)],
		"pr_": [0.13, 0.13, 0.13, 0.13, 0.0, 0.0, 0.0, 0.0], "pl": [0.0, 0.0, 0.0, 0.0, 0.13, 0.13, 0.13, 0.13]},
	"march": {"px": [0.06, -0.06], "pr": [-0.05, 0.05], "sz": [-0.04, 0.04], "sy": [-0.22, 0.22], "py": [0.12, -0.12], "sp": [0.06, 0.06],
		"fr": [Vector3(-0.01, 0.22, 0.10), Vector3.ZERO], "fl": [Vector3.ZERO, Vector3(0.01, 0.22, 0.10)], "b": 0.7,
		"al": [Vector3(0.22, 1.42, 0.31), Vector3(0.28, 1.06, 0.06)], "ar": [Vector3(-0.28, 1.06, 0.06), Vector3(-0.22, 1.42, 0.31)]},
	"sway_up": {"px": [0.08, -0.08], "pr": [0.09, -0.09], "sz": [-0.13, 0.13], "nz": [0.12, -0.12], "np": [-0.1, -0.1],
		"fl": [Vector3(0.06, 0, 0.02)], "fr": [Vector3(-0.06, 0, 0.0)], "b": 0.8,
		"al": [Vector3(0.44, 1.70, 0.13), Vector3(0.12, 1.80, 0.18)], "ar": [Vector3(-0.12, 1.80, 0.18), Vector3(-0.44, 1.70, 0.13)]},
	"jump": {"sp": [-0.03, -0.03], "np": [-0.15, -0.15], "sy": [0.12, -0.12], "hop": 1.0, "b": 1.3, "ny": [0.2, -0.2],
		"fl": [Vector3(0.05, 0, 0.03)], "fr": [Vector3(-0.05, 0, -0.03)], "pl": [0.12], "pr_": [0.12],
		"al": [Vector3(0.27, 1.74, 0.15)], "ar": [Vector3(-0.27, 1.74, 0.15)]},
	"flail": {"px": [0.08, -0.08], "sy": [0.4, -0.4], "sz": [-0.14, 0.14], "sp": [0.22, 0.02], "ny": [-0.3, 0.3], "nz": [0.2, -0.2],
		"fr": [Vector3(-0.08, 0.12, 0.08), Vector3(-0.08, 0, -0.04)], "fl": [Vector3(0.08, 0, -0.04), Vector3(0.08, 0.12, 0.08)],
		"al": [Vector3(0.30, 1.75, 0.18), Vector3(0.48, 1.25, 0.10), Vector3(0.22, 1.05, 0.33), Vector3(0.40, 1.45, 0.28)],
		"ar": [Vector3(-0.22, 1.05, 0.33), Vector3(-0.40, 1.45, 0.28), Vector3(-0.30, 1.75, 0.18), Vector3(-0.48, 1.25, 0.10)]},
	# onlookers at a fight (set_cheer): not in any dance set
	"fist": {"px": [0.03, -0.03], "sy": [0.12, -0.06], "sp": [0.1, 0.04], "np": [-0.16, -0.08],
		"fl": [Vector3(0.05, 0, 0.07)], "fr": [Vector3(-0.05, 0, -0.05)],
		"al": [Vector3(0.27, 1.80, 0.20), Vector3(0.25, 1.38, 0.30)], "ar": [Vector3(-0.17, 1.24, 0.32), Vector3(-0.19, 1.18, 0.30)]},
	"roar": {"sp": [-0.1, -0.05], "np": [-0.3, -0.22], "sz": [-0.05, 0.05], "dip": [0.0, 0.05], "b": 1.4,
		"fl": [Vector3(0.11, 0, 0.02)], "fr": [Vector3(-0.11, 0, -0.02)],
		"al": [Vector3(0.34, 1.86, 0.10), Vector3(0.30, 1.62, 0.20)], "ar": [Vector3(-0.34, 1.86, 0.10), Vector3(-0.30, 1.62, 0.20)]},
	"wild": {"px": [0.06, -0.06], "sz": [-0.12, 0.12], "sy": [0.25, -0.25], "np": [-0.2, -0.2], "nz": [0.12, -0.12], "hop": 0.5, "b": 1.2,
		"fl": [Vector3(0.09, 0, 0.02)], "fr": [Vector3(-0.09, 0, -0.02)],
		"al": [Vector3(0.52, 1.52, 0.12), Vector3(0.22, 1.90, 0.12), Vector3(0.44, 1.80, 0.20), Vector3(0.40, 1.30, 0.22)],
		"ar": [Vector3(-0.22, 1.90, 0.12), Vector3(-0.52, 1.52, 0.12), Vector3(-0.40, 1.30, 0.22), Vector3(-0.44, 1.80, 0.20)]},
	"lean": {"sp": [0.36, 0.30], "np": [-0.34, -0.28], "dip": [0.07, 0.09], "sy": [0.1, -0.1], "pz": [-0.03, -0.03], "b": 0.6,
		"fl": [Vector3(0.09, 0, 0.14)], "fr": [Vector3(-0.09, 0, -0.08)],
		"al": [Vector3(0.20, 1.22, 0.50), Vector3(0.26, 1.10, 0.38)], "ar": [Vector3(-0.26, 1.10, 0.38), Vector3(-0.20, 1.22, 0.50)]},
}
const SETS := [[], ["groove"], ["groove"], ["two_step", "groove", "twist"], ["clap", "pump", "twist", "sway_up", "march", "two_step"],
	["jump", "march", "flail", "pump", "sway_up", "flail"]]   # by dance level

class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, part: int) -> void:
		if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:   # Godot front faces wind clockwise
			var t := b
			b = c
			c = t
			var tn := nb
			nb = nc
			nc = tn
		v.append_array(PackedVector3Array([a, b, c]))
		n.append_array(PackedVector3Array([na, nb, nc]))
		for i in 3:
			uv.append(Vector2(part, 0.0))

	func mesh() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		var st := SurfaceTool.new()
		st.create_from_arrays(arr)
		st.index()   # corners alike in everything are worked out once: the same picture
		return st.commit()

# ---------------------------------------------------------------- build

func setup(t: Dictionary) -> void:
	template = t
	mat.shader = SHADER
	var un := uniforms(t)
	for k: String in un:
		mat.set_shader_parameter(k, un[k])
	var bw: float = t.get("build", 1.0)
	var belly: float = t.get("belly", 0.0)
	var height: float = t.get("height", 1.0)
	# female: only ring radii change, never heights, so the shader's painted y-bands still line up
	var fem: bool = t.get("female", false)
	var top_style: int = t.get("top_style", 0)
	var leg_style: int = t.get("leg_style", 0)
	var tp: Array = TOPS[top_style]
	var lg: Array = LEGS[leg_style]
	var loose: float = tp[3] * (0.55 if fem and top_style != 4 and top_style != 11 else 1.0)
	var sw: float = 1.0 + (tp[2] - 1.0) * (0.6 if fem and top_style != 4 else 1.0)
	var aw := 1.0 + (bw - 1.0) * 0.7       # limb thickness follows the build, a bit less
	var arm_w := aw * (0.88 if fem else 1.0)
	var hf := 0.96 if fem else 1.0         # head size
	var dx := (bw - 1.0) * 0.17 - (0.025 if fem else 0.0)   # shoulders move out with the build
	_lx = 0.092 + (bw - 1.0) * 0.05 + (0.008 if fem else 0.0) + maxf(lg[0] - 1.1, 0.0) * 0.06   # leg spacing (wider hips, baggy trousers)

	collision_layer = LAYER        # own layer: the player is never blocked by people, player.gd _squeeze slides past them
	collision_mask = 1 | LAYER
	puppet = puppet                # (a copy collides with nobody)
	wall_min_slide_angle = 0.0     # else they stop dead when walking nearly straight at a post (stair landing)
	add_to_group("characters")
	var shape := CapsuleShape3D.new()
	shape.radius = 0.24 * bw + belly * 0.5
	shape.height = 1.85 * height
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = shape.height * 0.5
	add_child(col)
	model.scale = Vector3.ONE * height
	add_child(model)

	var pelvis := _joint(model, "pelvis", PELVIS_AT, Vector3.ZERO)
	var spine := _joint(pelvis, "spine", SPINE_AT, PELVIS_AT)
	# torso in two lofts that cross at y ~1.03 with the same width and slope: hips on the pelvis, chest on the spine.
	# The top hangs over the trousers with a small lip at its hem (the shader changes colour at the same height).
	var b := Buf.new()
	var hem: float = tp[0]
	var crop := top_style == 10
	if crop:
		hem = 0.965   # the lip is the belt line
	var lip := 0.0 if crop or top_style == 9 else 0.012
	# rows: [y, rx, rz, centre z, female rx, female rz, female centre z shift]
	var pel := [[0.845, 0.120, 0.080, -0.004, 1.06, 1.05, -0.004], [0.875, 0.158, 0.100, -0.006, 1.08, 1.05, -0.006],
		[hem - 0.001, 0.167, 0.106, -0.006, 1.07, 1.05, -0.006], [hem, 0.170 + lip, 0.108 + lip, -0.004, 1.06, 1.03, -0.004],
		[0.985, 0.170, 0.110, 0.0, 1.02, 1.0, -0.002], [1.03, 0.161, 0.104, 0.004, 0.96, 0.97, 0.0], [1.08, 0.138, 0.088, 0.004, 0.9, 0.95, 0.0]]
	if hem < 0.9:   # the jacket covers the seat
		pel.remove_at(1)
	_loft(b, _torso(pel, bw, aw, belly, fem, loose), TORSO, 10, false, _boxy(10))
	if leg_style == 6:   # A-line mini skirt; the thighs carry its colour too, so a raised knee never shows a gap
		_loft(b, [[Vector3(0, 0.975, -0.002), 0.172 * bw, 0.112 * aw], [Vector3(0, 0.90, -0.004), 0.186 * bw, 0.125 * aw],
			[Vector3(0, 0.80, -0.002), 0.197 * bw, 0.140 * aw], [Vector3(0, 0.685, 0.0), 0.207 * bw, 0.158 * aw]],
			SKIRT, 12, false, PackedVector2Array(), Vector2i(0, 0), true)
	_add(pelvis, b, PELVIS_AT)
	b = Buf.new()
	var chest := [[0.985, 0.142, 0.092, 0.003, 0.98, 0.97, 0.0], [1.03, 0.160, 0.103, 0.006, 0.95, 0.96, 0.0],
		[1.11, 0.156, 0.103, 0.008, 0.86, 0.91, 0.0], [1.20, 0.163, 0.110, 0.010, 0.84, 0.96, 0.002],       # waist
		[1.295, 0.177, 0.120, 0.012, 0.88, 1.13, 0.013], [1.375, 0.185, 0.115, 0.003, 0.88, 1.02, 0.006],     # chest
		[1.425, 0.178, 0.097, -0.008, 0.88, 0.95, 0.0], [1.458, 0.142, 0.079, -0.013, 0.88, 0.92, 0.0],     # shoulder line
		[1.490, 0.088, 0.066, -0.012, 0.86, 0.9, 0.0], [1.512, 0.054, 0.050, -0.008, 0.86, 0.9, 0.0]]
	if crop:   # its hem stands off the bare waist
		chest.insert(2, [1.099, 0.153, 0.101, 0.008, 0.87, 0.91, 0.0])
		chest[3] = [1.10, 0.163, 0.111, 0.008, 0.88, 0.94, 0.002]
	_loft(b, _torso(chest, bw, aw, belly, fem, loose), TORSO, 10, false, _boxy(10))
	var nk := 0.86 if fem else 1.08
	_loft(b, [[Vector3(0, 1.44, -0.014), 0.074 * nk, 0.068 * nk], [Vector3(0, 1.49, -0.010), 0.059 * nk, 0.060 * nk],
		[Vector3(0, 1.60, 0.002), 0.053 * nk, 0.056 * nk]], NECK, 8)
	if top_style in [1, 2, 3, 5, 6, 7, 11]:   # collar / roll neck standing off the neck
		var cy := 1.545 if top_style == 2 else 1.524
		_loft(b, [[Vector3(0, 1.465, -0.012), 0.084 * nk, 0.078 * nk], [Vector3(0, cy, -0.009), 0.068 * nk, 0.069 * nk]],
			NECK, 8, false, PackedVector2Array(), Vector2i(0, 0), true)
	if top_style == 4:   # hoodie: the hood bunches up as a thick open collar around the neck base
		var hw := bw * (0.92 if fem else 1.0)
		# its back stays at z >= -0.10, inside long hair / the ponytail (z <= -0.11), so hair falls over the hood
		_loft(b, [[Vector3(0, 1.415, -0.012), 0.135 * hw, 0.086], [Vector3(0, 1.462, -0.018), 0.122 * hw, 0.086],
			[Vector3(0, 1.505, -0.022), 0.098 * hw, 0.077], [Vector3(0, 1.532, -0.028), 0.080 * hw, 0.066]],
			TORSO, 10, false, PackedVector2Array(), Vector2i(0, 0), true)
	_add(spine, b, SPINE_AT)

	# head (+ nose, ears, hair, hat) on the neck pivot
	var neck := _joint(spine, "neck", NECK_POS, SPINE_AT)
	neck.scale = HEAD_S
	b = Buf.new()
	var rings := []
	var jaw_w: float = 0.93 if fem else 1.0 + 0.10 * (absf(sin(float(t.get("face_id", 0)) * 2.3)) - 0.3)   # men: from narrow to square
	for r in HEAD_RINGS:
		var jaw := lerpf(jaw_w, 1.0, smoothstep(1.64, 1.70, r[0]))
		rings.append([Vector3(0, r[0], r[3]), r[1] * hf * jaw, r[2] * hf])
	_loft(b, rings, HEAD, 12)
	var nz := 0.111 if fem else 0.117
	_pyramid(b, [Vector3(0, 1.717, 0.082), Vector3(0.017, 1.664, 0.080), Vector3(-0.017, 1.664, 0.080)],
		Vector3(0, 1.669, nz * hf), HEAD)
	for s in [-1.0, 1.0]:
		var ex: float = s * 0.069 * hf
		_pyramid(b, [Vector3(ex, 1.734, 0.010), Vector3(ex, 1.730, -0.018),
			Vector3(ex, 1.680, -0.008), Vector3(ex, 1.684, 0.008)], Vector3(s * 0.086 * hf, 1.712, -0.016), HEAD)
	Hair.build(b, HEAD_RINGS, hf, t.get("hair_style", 0), t.get("hat", 0), _loft)
	_add(neck, b, NECK_AT)

	for s in [-1.0, 1.0]:
		var sd := _side(s)   # facing +z, the character's left is +x
		# arm: shoulder -> elbow -> wrist, the hand hangs off the forearm
		var S := Vector3(s * (0.184 + dx), 1.41, -0.008)
		var E := Vector3(s * (0.212 + dx), 1.115, -0.02)
		var W := Vector3(s * (0.225 + dx), 0.86, 0.008)
		var hand := 0.9 if fem else 1.0
		var tip := W + Vector3(-s * 0.008, -0.175, 0.014) * (0.93 if fem else 1.0)
		var sh := _joint(spine, "shoulder_" + sd, S, SPINE_AT)
		b = Buf.new()
		rings = []
		# a rounded deltoid that grows out of the shoulder line; short sleeves are loose and end in a lip
		var st: float = tp[1]   # sleeve end, -1 bare arm
		var bare := st != 0.0 and top_style != 12
		var arm := [[-0.13, 0.020, 0.026, 0.030], [-0.085, 0.043, 0.048, 0.016], [0.02, 0.057, 0.062, 0.003]]
		if st < 0.0:
			arm = [[-0.12, 0.018, 0.024, 0.030], [-0.07, 0.038, 0.044, 0.016], [0.04, 0.050, 0.055, 0.004], [0.30, 0.050, 0.056]]
		elif st > 0.0:
			arm.append_array([[0.16, 0.058 * lerpf(1.0, sw, 0.5), 0.064 * lerpf(1.0, sw, 0.5)], [st, 0.057 * sw, 0.062 * sw], [st + 0.005, 0.046, 0.049]])
		else:
			arm.append_array([[0.16, 0.058, 0.064], [0.45, 0.055 * sw, 0.060 * sw]])
		arm.append_array([[0.80, 0.042, 0.046], [1.08, 0.040, 0.043]] if st != 0.0 else [[0.80, 0.047 * sw, 0.050 * sw], [1.08, 0.044 * sw, 0.047 * sw]])
		for r in arm:
			var inward: float = r[3] if r.size() > 3 else 0.0   # the dome leans toward the neck
			rings.append([S.lerp(E, r[0]) - Vector3(s * inward, 0, 0), r[1] * arm_w, r[2] * arm_w])
		_loft(b, rings, UPPER_ARM, 8, false, PackedVector2Array(), Vector2i(1, 0))
		_add(sh, b, S)
		var el := _joint(sh, "elbow_" + sd, E, S)
		b = Buf.new()
		rings = []
		var fa: Array
		if bare:   # a real forearm: full below the elbow, tapering to the wrist
			fa = [[-0.07, 0.039, 0.042], [0.22, 0.044, 0.050], [0.65, 0.035, 0.039], [1.02, 0.026, 0.031]]
		elif st > 0.0:
			fa = [[-0.07, 0.042, 0.045], [0.25, 0.046, 0.050], [0.7, 0.038, 0.041], [1.0, 0.036, 0.039]]
		else:   # the sleeve bunches up over the cuff
			fa = [[-0.07, 0.044 * sw, 0.047 * sw], [0.25, 0.047 * sw, 0.051 * sw], [0.70, 0.041 * sw, 0.045 * sw], [0.87, 0.043 * sw, 0.046 * sw], [1.0, 0.036, 0.039]]
		for r in fa:
			rings.append([E.lerp(W, r[0]), r[1] * arm_w, r[2] * arm_w])
		_loft(b, rings, FOREARM, 8)
		if s < 0.0:   # the right hand hangs on a wrist of its own
			_add(el, b, E)
			b = Buf.new()
		# hand: palm, then the fingers curl in toward the thigh; a separate thumb in front
		rings = []
		for r in [[-0.04, 0.022, 0.029, 0.0], [0.40, 0.024, 0.048, 0.0], [0.62, 0.021, 0.046, 0.004], [0.95, 0.014, 0.034, 0.030]]:
			rings.append([W.lerp(tip, r[0]) + Vector3(-s * r[3], 0, 0), r[1] * hand, r[2] * hand])
		_loft(b, rings, HAND, 7, false, PackedVector2Array(), Vector2i(0, 1))
		_loft(b, [[W + Vector3(-s * 0.006, -0.025, 0.026), 0.014 * hand, 0.015 * hand],
			[W + Vector3(-s * 0.016, -0.070, 0.055), 0.013 * hand, 0.013 * hand],
			[W + Vector3(-s * 0.026, -0.104, 0.060), 0.009 * hand, 0.009 * hand]], HAND, 4, false, PackedVector2Array(), Vector2i(0, 1))   # thumb
		var wrist_ := el
		if s < 0.0:
			wrist_ = _joint(el, "hand_r", W, E)
		_add(wrist_, b, E if s > 0.0 else W)
		if s < 0.0:
			_hand = wrist_.get_child(0)
			_flat = _hand.mesh
			_size = hand

		# leg: hip -> knee -> ankle
		var H := Vector3(s * (_lx + 0.008), 0.93, 0.0)
		var K := Vector3(s * _lx, 0.5, 0.0)
		var A := Vector3(s * _lx, ANKLE_Y, 0.0)
		var hip := _joint(pelvis, "hip_" + sd, H, PELVIS_AT)
		b = Buf.new()
		rings = []
		# [y, rx, rz, female factor]: women slimmer at the knee, fuller at the hip; widths follow LEGS
		for r in [[0.465, 0.050, 0.054, 0.92], [0.55, 0.060, 0.065, 0.95], [0.72, 0.072, 0.080, 1.0], [0.84, 0.077, 0.088, 1.05],
				[0.91, 0.066, 0.080, 1.06], [0.95, 0.042, 0.055, 1.06]]:
			var lw: float = aw * (r[3] if fem else 1.0) * lerpf(lg[1], lg[0], smoothstep(0.46, 0.74, r[0]))
			rings.append([Vector3(s * (_lx + (r[0] - 0.47) * 0.016), r[0], 0.0), r[1] * lw, r[2] * lw])
		_loft(b, rings, THIGH, 8, false, PackedVector2Array(), Vector2i(1, 0))
		_add(hip, b, H)
		var knee := _joint(hip, "knee_" + sd, K, H)
		b = Buf.new()
		rings = []
		var kw: float = lg[1]
		var bt: float = lg[2]
		var calf: Array
		if leg_style == 6:   # tights
			calf = [[0.062, 0.031, 0.037, -0.002], [0.16, 0.036, 0.043, -0.006], [0.33, 0.047, 0.055, -0.012], [0.45, 0.044, 0.049, -0.003], [0.535, 0.045, 0.049, 0.0]]
		elif leg_style == 7:   # three-quarter length: the wide leg ends in a lip below the knee
			calf = [[0.062, 0.033, 0.040, -0.002], [0.16, 0.038, 0.046, -0.006], [0.33, 0.050, 0.058, -0.012], [0.408, 0.048, 0.054, -0.006],
				[0.412, 0.053 * kw, 0.060 * kw, 0.0], [0.535, 0.050 * kw, 0.055 * kw, 0.0]]
		else:   # the hem falls over the shoe, wider at the back
			calf = [[lg[3], 0.047 * bt, 0.060 * bt, 0.006 + (bt - 1.0) * 0.02], [0.14, 0.046 * lerpf(kw, bt, 0.75), 0.054 * lerpf(kw, bt, 0.75), 0.0],
				[0.34, 0.054 * lerpf(kw, bt, 0.2), 0.061 * lerpf(kw, bt, 0.2), -0.006], [0.535, 0.050 * kw, 0.055 * kw, 0.0]]
		for r in calf:
			var cw := aw * (0.92 if fem else 1.0)
			rings.append([Vector3(s * _lx, r[0], r[3]), r[1] * cw, r[2] * cw])
		_loft(b, rings, SHIN, 8)
		_add(knee, b, K)
		var ankle := _joint(knee, "ankle_" + sd, A, K)
		b = Buf.new()
		rings = []   # shoe, lofted heel -> toe with a flat sole at y = 0: [z, centre y, rx, ry]
		for r in [[-0.066, 0.046, 0.036, 0.046], [-0.038, 0.056, 0.047, 0.056], [0.03, 0.052, 0.051, 0.052],
				[0.10, 0.041, 0.052, 0.041], [0.15, 0.032, 0.045, 0.032], [0.176, 0.024, 0.029, 0.024]]:   # chunky trainers
			var f := 0.98 if fem else 1.1
			rings.append([Vector3(s * (_lx + r[0] * 0.08), r[1], r[0] * f), r[2] * f, r[3]])
		_loft(b, rings, SHOE, 6, true, PackedVector2Array(SHOE_SHAPE))
		_add(ankle, b, A)
		_rest[sd] = {"S": S, "E": E, "P": W.lerp(tip, 0.45), "W": W, "H": H, "K": K, "A": A}
	_feet = [_rest["l"]["A"], _rest["r"]["A"]]
	_style = randi() % 60
	_lod_n = randi() % 4
	_boff = float(randi() % 16) / BPS + randf_range(-0.03, 0.03)   # whole beats: on the music, not in lockstep

# Ring profile between an ellipse and a box: flatter chest and back, squarer sides.
static func _boxy(sides: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for j in sides:
		var a := TAU * j / sides + PI * 0.5
		out.append(Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.82), signf(sin(a)) * pow(absf(sin(a)), 0.82)))
	return out

# Everything the shader needs for this template (also used by extras.gd).
static func uniforms(t: Dictionary) -> Dictionary:
	var out := {}
	for k: String in t:
		if not k in NO_UNIFORM:
			out[k] = t[k]
	var tp: Array = TOPS[t.get("top_style", 0)]
	out["hem"] = tp[0]
	out["sleeve"] = 0.0 if tp[1] == 0.0 else (2.0 if tp[1] < 0.0 else 1.41 - 0.295 * float(tp[1]))
	out["faces"] = Faces.atlas()
	if not t.has("hair2"):
		out["hair2"] = t["hair"]
	return out

func _torso(rows: Array, bw: float, aw: float, belly: float, fem: bool, loose := 0.0) -> Array:
	var out := []
	for r in rows:
		var bl: float = belly * clampf(1.0 - absf(r[0] - 1.1) / 0.18, 0.0, 1.0)   # belly bulge around y 1.1
		var fx: float = r[4] if fem else 1.0
		var fz: float = r[5] if fem else 1.0
		var fc: float = r[6] if fem else 0.0
		# loose cloth falls straight from the chest instead of following the waist
		var lw := loose * smoothstep(0.92, 1.03, r[0]) * (1.0 - smoothstep(1.22, 1.34, r[0]))
		if r[0] < 1.09 and r[1] < 0.145:
			lw = 0.0   # the hidden ends of the two lofts stay inside when the back bends
		var rx: float = r[1] * fx
		var rz: float = r[2] * fz
		rx = lerpf(rx, 0.180 * (0.90 if fem else 1.0), lw) + 0.004 * loose * (1.0 if r[0] < 1.4 else 0.0)
		rz = lerpf(rz, 0.119, lw) + 0.004 * loose * (1.0 if r[0] < 1.4 else 0.0)
		out.append([Vector3(0, r[0], r[3] + fc + bl * 0.7), rx * bw, rz * aw + bl])
	return out

static func _side(s: float) -> String:
	return "l" if s > 0.0 else "r"

func _joint(parent: Node3D, id: String, at: Vector3, parent_at: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = id
	j.position = at - parent_at
	parent.add_child(j)
	joints[id] = j
	return j

# Mesh under a pivot whose rest position (model space) is `origin`: vertices stay in rest-pose
# model coordinates, which the shader paints from.
func _add(parent: Node3D, b: Buf, origin: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = mat
	mi.position = -origin
	parent.add_child(mi)

# ---------------------------------------------------------------- actions

func busy() -> bool:   # (a puppet does as it is told: a new action replaces the running one)
	return not puppet and (_action != "" or _leaning)

func pick_spot() -> Vector3:
	return model.global_transform * PICK

func pick_up(obj: Node3D) -> void:
	if busy() or held != null or obj == null:
		return
	_pending = obj
	_grab_at = model.global_transform.affine_inverse() * obj.global_position   # reach where it really is
	_start("pickup")

# Raises the glass. With somebody in front who has one as well (or `mate`), the two glasses really touch, half way between them.
func cheers(mate: Node3D = null) -> void:
	if busy() or held == null:
		return
	mate = mate if mate != null else _facing_me()
	_meet = Vector3.INF
	if mate != null:
		var h: float = (mate.get("model") as Node3D).scale.y if mate.get("model") is Node3D else 1.0
		_meet = (global_position + mate.global_position) * 0.5 + Vector3(0, CLINK_Y * (h + model.scale.y) * 0.5, 0)
	_start("cheers")

func _facing_me() -> Node3D:
	var best: Node3D = null
	var bd := 1.45
	var ahead := Basis(Vector3.UP, rotation.y).z
	for c: Node3D in get_tree().get_nodes_in_group("characters"):
		if c == self or absf(c.global_position.y - global_position.y) > 0.3:
			continue
		var theirs: Variant = c.get("held")
		if theirs == null or not is_instance_valid(theirs) or _kind_of(theirs) == "":
			continue
		var to := c.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > 0.4 and d < bd and ahead.dot(to / d) > 0.8 and Basis(Vector3.UP, c.rotation.y).z.dot(to / d) < -0.7:
			bd = d
			best = c
	return best

# at: world point to leave the held item on (a table top), or INF = the floor in front.
func put_down(at := Vector3.INF) -> void:
	if not busy() and held != null:
		_put_at = at
		_grab_at = PICK if at == Vector3.INF else model.global_transform.affine_inverse() * at
		_start("putdown")

# ---------------------------------------------------------------- crowd API
# Contract used by scripts/crowd/*. One-shot actions emit action_finished(name) and are ignored while busy().
# (First versions are simple; the Animation pass makes them look good without changing signatures.)

# Reach forward at counter height; at GRIP_T a new item ("beer", "cigarette") appears in the right hand as `held`.
func grab(kind: String) -> void:
	if busy() or held != null:
		return
	_grab_kind = kind
	_start("grab")

# Holding on: a drink swallows again and again where it is, a cigarette goes round from "away" back to the mouth.
func _stay_at_mouth(dt: float) -> void:
	if _action == "drink" and _at > 0.9:
		_fx["gulp"] = float(_fx.get("gulp", 0.0)) + dt
		_at = 0.9 + (0.0 if _gkind == "long_drink" else pingpong(float(_fx["gulp"]) * 0.42, 0.2))
	elif _action == "smoke_puff" and _at >= 1.9:
		_at -= 1.5
		_fx.erase("puff")
		_crossfade(0.3)

func drink() -> void:
	if not busy() and held != null:
		_start("drink")

# Lights a cigarette, which appears in the left hand as `held_l`.
func light_up() -> void:
	if not busy() and held_l == null:
		_start("light_up")

func smoke_puff() -> void:
	if not busy() and held_l != null:
		_start("smoke_puff")

func drop_cigarette() -> void:
	if held_l != null:
		held_l.queue_free()
		held_l = null

# Throws a ping-pong ball toward `target` (world point); ball_released(from) fires when it leaves the hand.
func throw_ball(target: Vector3) -> void:
	if busy():
		return
	face(target)
	_start("throw")

func _make_ball() -> void:
	_prop = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.02
	sm.height = 0.04
	sm.radial_segments = 8
	sm.rings = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.96, 0.96, 0.92)
	sm.material = m
	(_prop as MeshInstance3D).mesh = sm
	_prop.top_level = true
	add_child(_prop)
	_prop.global_position = _ball_at()

# Lifts a party cup (appears in the right hand), drinks it and drops it again.
func drink_cup() -> void:
	if busy():
		return
	_start("drink_cup")

func _stow() -> void:
	if held != null:
		_stowed = held
		held.visible = false

func _palm() -> Vector3:
	return _hand.get_parent_node_3d().global_transform * ((_rest["r"]["P"] as Vector3) - (_rest["r"]["W"] as Vector3))

func _ball_at() -> Vector3:   # on the fingers, just proud of the hand
	return _palm() + Basis(Vector3.UP, rotation.y) * Vector3(0.012, 0.022, 0.028)

func _release_ball() -> void:
	var from := _ball_at()
	_prop.free()
	_prop = null
	if not _echo:
		ball_released.emit(from)

# Turns to the target and jabs; punch_landed(target) fires at contact.
func punch(target: Node3D) -> void:
	if busy() or target == null:
		return
	face(target.global_position)
	_punch_target = target
	_start("punch")

# Stagger away from `from`; interrupts any action.
func get_hit(from: Vector3) -> void:
	if _down or _action in ["pull_in", "cuff"] or _action in STAY28:   # (nobody hits a man on the floor)
		return
	if _box_on:   # a boxer keeps his stance: flinch only
		box_hit(1 if to_local(from).x < 0.0 else -1, true)
		return
	_end_fx()
	_pending = null
	_grab_kind = ""
	_punch_target = null
	_start("hit")
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else -model.global_basis.z
	velocity.x = away.x * 2.5
	velocity.z = away.z * 2.5

# Looping overlays (keep playing while walking/standing until switched off).
func set_talking(on: bool) -> void:
	talking = on

# 0 off, 1 sway, 2 sway + slight head bob, 3 strong head bob, 4 hands + bob + sway, 5 full flailing.
func set_dance(level: int) -> void:
	dance_level = clampi(level, 0, 5)

# One MOVES entry on repeat at a dance level ("" = back to the level's own dance), eased in.
func set_cheer(move: String, level: int) -> void:
	if not busy():
		_crossfade(0.4)
	cheer_move = move
	set_dance(level)
	if dance_level > 0:   # at 0 the last move fades out
		_lv = Vector2i(dance_level, dance_level)

func face(p: Vector3) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() > 0.01:
		rotation.y = atan2(d.x, d.z)

# Hand-held props: "beer", "long_drink", "cup", "cigarette". Drinks have their origin at the base.
static func make_item(kind: String) -> Node3D:
	var n := Node3D.new()
	n.name = kind
	n.set_meta("kind", kind)
	match kind:
		"cigarette":
			var mi := _cyl(n, 0.0045, 0.0045, 0.085, Color(0.95, 0.93, 0.88), 0.0)
			mi.rotation.x = PI * 0.5
			var em := MeshInstance3D.new()   # glowing tip, shown once lit
			var bm := BoxMesh.new()
			bm.size = Vector3(0.012, 0.012, 0.01)
			var emm := StandardMaterial3D.new()
			emm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			emm.albedo_color = Color(1.0, 0.4, 0.1)
			bm.material = emm
			em.mesh = bm
			em.position.z = 0.043
			em.name = "ember"
			em.visible = false
			n.add_child(em)
		"cup":   # same size and colour as the cups on the game tables
			_cyl(n, Games.CUP_R_BOT, Games.CUP_R_TOP, Games.CUP_H, Color(0.9, 0.08, 0.08), Games.CUP_H * 0.5)
		"long_drink":   # as props/jobs.gd long_drink
			_cyl(n, 0.027, 0.034, 0.12, JobProps.COLA if randf() < 0.5 else Color(JobProps.CLEAR, 0.45), 0.065)
			_cyl(n, 0.03, 0.037, 0.16, Color(0.75, 0.88, 0.95, 0.3), 0.08)
			var straw := _cyl(n, 0.004, 0.004, 0.17, Color(0.95, 0.95, 0.92), 0.135)
			straw.position.x = 0.012
			straw.name = "straw"
		"shot":
			_cyl(n, 0.016, 0.02, 0.045, Color(0.85, 0.55, 0.12), 0.028)
			_cyl(n, 0.019, 0.025, 0.065, Color(0.8, 0.9, 0.95, 0.35), 0.0325)
		_:   # beer bottle
			var mi := MeshInstance3D.new()
			mi.mesh = Grip.bottle()
			n.add_child(mi)
	return n

# A cigarette with `left` of it (1 new .. 0 the stub): the paper gets shorter from the tip, the mouth end stays where it is.
const CIG_STUB := 0.016   # where the tip of the stub is (the middle of the cigarette is 0, the mouth end -0.0425)

static func burn(item: Node3D, left: float, stub := CIG_STUB) -> void:
	var tip := lerpf(stub, 0.043, clampf(left, 0.0, 1.0))
	var paper := item.get_child(0) as MeshInstance3D
	var long := tip - 0.0005 + 0.0425
	paper.scale.y = long / 0.085
	paper.position.z = -0.0425 + long * 0.5
	(item.get_node("ember") as Node3D).position.z = tip

static func _cyl(parent: Node3D, r_bottom: float, r_top: float, height: float, color: Color, y: float) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bottom
	cm.top_radius = r_top
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position.y = y
	parent.add_child(mi)
	return mi

# ---------------------------------------------------------------- the right hand round a glass (grip.gd)

# What it is held like, "" = not in the fist (a cigarette).
static func _kind_of(item: Variant) -> String:
	if item == null or not is_instance_valid(item):
		return ""
	var n: Node3D = item
	var made: Array = n.get_meta("made", [""])
	var k := str(n.get_meta("kind", "long_drink" if str(made[0]) == "long_drink" else "beer"))
	return k if Grip.THINGS.has(k) else ""

# Every frame before the keys: what the hand is shaped for now. On its way to a thing it is open and turned already.
func _wrap(dt: float) -> void:
	var k := ""
	var closed := true
	if held != null and held.visible:
		k = _kind_of(held)
	elif _prop != null and _prop.has_meta("kind"):
		k = _kind_of(_prop)
		closed = _prop.visible
	if k == "":
		closed = false
		match _action:
			"pickup": k = _kind_of(_pending)
			"grab": k = _grab_kind if Grip.THINGS.has(_grab_kind) else ""
			"take": k = _take_kind if _at < GIVE_T + 0.25 else ""
			"drink_cup": k = "cup" if _at < CUP_T + 0.1 else ""
	if k != "":
		_gkind = k
	_gclosed = closed
	_gw = 1.0 if closed else move_toward(_gw, 1.0 if k != "" else 0.0, dt * 5.0)
	if _gw <= 0.0:
		_gkind = ""
	_dress_hand()

func _dress_hand() -> void:
	if _gkind != "":
		_gh = _grip_height()
		_gax = Grip.axis(_gkind, _gh, _size * model.scale.y) * _size
	if _gkind == "" or (not _gclosed and _gw < 0.5):
		_gfix = Vector3.ZERO if _gkind == "" else _gfix
		if _hand.mesh != _flat:
			_hand.mesh = _flat
			_hand.scale = Vector3.ONE
			_hand.position = -(_rest["r"]["W"] as Vector3)
		return
	var m := Grip.fist(Buf, HAND, _gkind, _gh, _size * model.scale.y, _gclosed)
	if _hand.mesh != m:
		_hand.mesh = m
		_hand.scale = Vector3.ONE * _size
		_hand.position = -Grip.AT * _size

# Height of the palm above the thing's base (metres): the hand slides along it for the floor and for a hand-over.
func _grip_height() -> float:
	var th: Dictionary = Grip.THINGS[_gkind]
	var h: float = th["h"]
	match _action:
		"pickup": return lerpf(th["low"], h, smoothstep(GRIP_T + 0.25, 1.65, _at))
		"putdown": return lerpf(h, th["low"], smoothstep(0.1, 0.5, _at)) if _grab_at.y < 0.3 else h
		"give": return lerpf(h, th["give"], smoothstep(0.1, GIVE_T - 0.15, _at) * (1.0 - smoothstep(GIVE_T + 0.3, 1.2, _at)))
		"take": return lerpf(th["take"], h, smoothstep(GIVE_T + 0.2, 1.15, _at))
	return h

# Model space: from a palm target (hand straight ahead) to the axis of the thing at palm height.
func _grip_off() -> Vector3:
	if _gkind == "":
		return Vector3.ZERO
	return Vector3(_gax.x, 0.0, -_gax.y - (_rest["r"]["P"] as Vector3).distance_to(_rest["r"]["W"]))

# Palm target for a thing standing upright with its base there (model space).
func _over(base: Vector3) -> Vector3:
	return base + Vector3(0, (_gh if _gkind != "" else 0.08) / model.scale.y, 0) - _grip_off()

# Palm target that puts its mouth on the lips, wherever the head is.
func _to_lips() -> Vector3:
	var at := Vector3(0.0, LIP.y, 0.006 + 0.088 * (0.96 if template.get("female", false) else 1.0)) - NECK_AT
	var lip := (joints["pelvis"] as Node3D).transform * (joints["spine"] as Node3D).transform * (joints["neck"] as Node3D).transform * at
	var m: Vector3 = Grip.THINGS[_gkind]["mouth"]
	return lip - Basis(Vector3.RIGHT, _tilt) * (m - Vector3(0, _gh, 0)) / model.scale.y - _grip_off()

# Palm target that makes it touch the other one at _meet, `gap` short of it.
func _to_clink(gap: float) -> Vector3:
	var at := model.global_transform.affine_inverse() * _meet
	var far := -INF
	var p := Vector3.ZERO
	for k: Array in Grip.THINGS[_gkind]["shape"]:   # its foremost point
		var q := Basis(Vector3.RIGHT, _tilt) * Vector3(0, k[0], k[1])
		if q.z > far:
			far = q.z
			p = q
	return at - (p - Basis(Vector3.RIGHT, _tilt) * Vector3(0, _gh, 0)) / model.scale.y - Vector3(0, 0, gap) - _grip_off()

# Where the arm as it is now brings that axis, and how the hand sits (space of the spine).
func _grip_now(sh: Node3D, el: Node3D, inv: Basis) -> Transform3D:
	var r: Dictionary = _rest["r"]
	var arm := Basis(sh.basis.get_rotation_quaternion() * el.basis.get_rotation_quaternion())
	var fore := (r["W"] as Vector3) - (r["E"] as Vector3)
	var b := Grip.hold((arm * fore).normalized(), inv * Vector3(0.0, cos(_tilt), sin(_tilt)), inv.z)
	if _gw < 1.0:
		b = arm.slerp(b, smoothstep(0.0, 1.0, _gw))
	var wrist_ := sh.position + sh.quaternion * ((r["E"] as Vector3) - (r["S"] as Vector3)) + arm * fore
	return Transform3D(b, wrist_ + b * _gax)

# Every action begins here (the boxing ones in _box_start); `from` = seconds already gone.
func _start(a: String, from := 0.0) -> void:
	if puppet and _action != "":
		_end_fx()
	_echo = _net_in
	_action = a
	_at = from
	_fx = {}
	velocity.x = 0.0   # stop dead so the model-space targets stay on the object
	velocity.z = 0.0
	_feet_from = _feet.duplicate()
	_crossfade(0.07 if a == "hit" else (0.16 if a in KEYS_CO else 0.22))
	_dress(a)
	_tell(a)

# Things that only exist during an action.
func _dress(a: String) -> void:
	if a in ["throw", "drink_cup", "puke", "knock", "shot", "wipe", "embarrassed"]:
		_stow()
	match a:
		"throw": _make_ball()
		"puke": _make_puke()
		"shot":
			_prop = make_item("shot")
			_prop.top_level = true
			add_child(_prop)
			_place(_prop)
		"wipe": _make_rag()
		"pour": _make_pour()

# Cut off without an end (back to the overlays).
func _cut(fade: float) -> void:
	_crossfade(fade)
	_action = ""
	_tell("")

# The upper body eases from its present pose into whatever comes next.
func _crossfade(t: float) -> void:
	var j := joints
	_snap = [j["pelvis"].position]
	for n: String in FADE:
		_snap.append((j[n] as Node3D).quaternion)
	_snap_w = 1.0
	_snap_t = t

func _end_fx() -> void:
	if _lighter != null and is_instance_valid(_lighter):
		_lighter.queue_free()
	_lighter = null
	if _thumb != null:
		_thumb.visible = false
	_tilt = 0.0
	if _stowed != null and is_instance_valid(_stowed):
		_stowed.visible = true
	_stowed = null
	if _prop != null:
		if _action == "throw" and not _echo:   # interrupted before the release: the table still waits for the ball
			_release_ball()
		else:
			_prop.queue_free()
			_prop = null

static func _k(t: float, hip: float, pz: float, sp: float, nk: float, r: Vector3, ex := {}) -> Array:
	return [t, hip, pz, sp, nk, r, ex]

# Keys: [time, hip height, pelvis z, spine pitch, neck pitch, right palm target (model space), optional extras dict]
# Extras (see EX0): "sy" "sz" "ny" "nz" "px" "pr" "py" "tilt" floats, "lw" left-hand weight with "l" its palm target,
# "fl"/"fr" left/right foot offsets. Missing floats are 0; a missing "l" holds the neighbour's value.
func _keys(a: String) -> Array:
	if a in KEYS11:
		return _keys11(a)
	if a in KEYS12:
		return _keys12(a)
	if a in KEYS13:
		return _keys13(a)
	if a in KEYS28:
		return _keys28(a)
	if a in KEYS_CO:
		return _keys_co(a)
	var rest: Vector3 = _rest["r"]["P"]
	var lrest: Vector3 = _rest["l"]["P"]
	var grab := _over(_grab_at)
	var above := grab + Vector3(0, 0.12, -0.03)
	var low := clampf((0.9 - _grab_at.y) / 0.9, 0.0, 1.0)   # reaching down to it: the lower, the deeper he bends
	var lean := 0.14 + 1.18 * low
	var hip := 0.925 - 0.45 * low
	var pz := 0.04 - 0.14 * low
	match a:
		"pickup":
			return [[0.0, 0.925, 0.0, 0.0, 0.0, rest], [0.55, hip + 0.02, pz, lean * 0.93, -lean * 0.55, above],
				[GRIP_T, hip, pz, lean, -lean * 0.55, grab], [1.0, hip, pz, lean, -lean * 0.55, grab],
				[1.75, 0.925, 0.0, 0.05, 0.0, HOLD]]
		"cheers":   # a small dip, up and out to the other glass, a clink, back
			if _meet != Vector3.INF:
				var there := model.global_transform.affine_inverse() * _meet
				var far := clampf(Vector2(there.x, there.z).length() - 0.50, 0.0, 0.3)   # leans over to them
				var e := func(gap: float, tilt: float, w := 1.0) -> Dictionary:
					return {"meet": w, "gap": gap, "tilt": tilt, "sy": 0.2, "nz": 0.04, "el": 0.35, "fl": Vector3(0, 0, 0.4 * far)}
				return [_k(0.0, 0.925, 0.0, 0.0, 0.0, HOLD),
					_k(0.16, 0.912, -0.01, 0.03, 0.03, HOLD + Vector3(-0.01, -0.05, -0.03), {"sy": -0.06}),
					_k(0.48, 0.925 - 0.1 * far, 0.02 + 0.4 * far, 0.02 + 0.8 * far, -0.06, RAISE, e.call(0.10, -0.10)),
					_k(0.62, 0.925 - 0.1 * far, 0.03 + 0.45 * far, 0.04 + 0.9 * far, -0.06, RAISE, e.call(0.0, 0.10)),
					_k(0.72, 0.925 - 0.1 * far, 0.03 + 0.45 * far, 0.04 + 0.9 * far, -0.06, RAISE, e.call(0.0, 0.10)),
					_k(0.95, 0.925 - 0.05 * far, 0.02 + 0.2 * far, 0.02 + 0.4 * far, -0.10, RAISE, e.call(0.07, -0.04)),
					_k(1.45, 0.925, 0.0, 0.0, 0.0, HOLD)]
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, HOLD),
				_k(0.16, 0.912, -0.01, 0.03, 0.03, HOLD + Vector3(-0.01, -0.05, -0.03), {"sy": -0.06}),
				_k(0.52, 0.93, 0.02, 0.0, -0.12, RAISE, {"sy": 0.16, "tilt": -0.1, "nz": 0.05}),
				_k(0.66, 0.93, 0.03, 0.04, -0.12, RAISE + Vector3(0.02, 0.0, 0.05), {"sy": 0.2, "tilt": 0.12, "nz": 0.05}),
				_k(0.95, 0.93, 0.02, 0.0, -0.14, RAISE + Vector3(0, 0.02, -0.02), {"sy": 0.14, "tilt": -0.05, "nz": 0.05}),
				_k(1.45, 0.925, 0.0, 0.0, 0.0, HOLD)]
		"grab":   # reach to counter height, close the hand (item appears at GRAB_T), draw it in to the carry pose
			var pre := Vector3(-0.22, 0.98, 0.3)
			var reach := Vector3(-0.13, 1.02, 0.5)
			var cnt := Vector3(0.24, 0.98, 0.3)   # the free hand rests on the counter
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}),
				_k(0.25, 0.915, 0.02, 0.1, 0.06, pre, {"l": cnt, "lw": 0.6, "sy": 0.1}),
				_k(0.5, 0.91, 0.05, 0.17, 0.12, reach, {"l": cnt, "lw": 0.8, "sy": 0.12}),
				_k(GRAB_T, 0.905, 0.05, 0.18, 0.12, reach + Vector3(0, 0, 0.02), {"l": cnt, "lw": 0.8, "sy": 0.12}),
				_k(0.8, 0.915, 0.03, 0.12, 0.08, Vector3(-0.14, 1.04, 0.44), {"l": cnt, "lw": 0.6, "sy": 0.06}),
				_k(1.1, 0.925, 0.0, 0.06, 0.02, Vector3(-0.2, 1.1, 0.36), {"l": lrest, "lw": 0.2}),
				_k(1.4, 0.925, 0.0, 0.05, 0.0, HOLD, {"l": lrest})]
		"drink":   # bottle to the mouth, head back, swallow, down again
			var mid := Vector3(-0.19, 1.34, 0.32)
			if _gkind == "long_drink":   # through the straw: glass up, head down to it
				return [_k(0.0, 0.925, 0.0, 0.0, 0.0, HOLD),
					_k(0.35, 0.925, 0.0, 0.0, 0.02, mid - Vector3(0, 0.08, 0), {"tilt": -0.1, "el": 0.35}),
					_k(0.68, 0.922, 0.0, 0.09, 0.17, mid, {"tilt": -0.42, "el": 0.95, "lip": 1.0}),
					_k(1.14, 0.922, 0.0, 0.09, 0.17, mid, {"tilt": -0.42, "el": 0.95, "lip": 1.0}),
					_k(1.32, 0.925, 0.0, 0.0, -0.04, mid - Vector3(0, 0.08, 0), {"tilt": -0.08, "el": 0.35}),
					_k(1.65, 0.925, 0.0, 0.0, 0.0, HOLD)]
			var tip := 0.0 if _gkind == "beer" else 0.45   # a cup needs less
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, HOLD),
				_k(0.34, 0.925, 0.0, 0.0, -0.06, mid, {"tilt": -0.55, "el": 0.45}),
				_k(0.62, 0.925, -0.01, -0.05, -0.30, SIP_AT, {"tilt": -1.60 + tip, "nz": 0.04, "el": 0.7, "lip": 1.0}),
				_k(0.90, 0.925, -0.015, -0.08, -0.42, SIP_AT, {"tilt": -1.90 + tip, "nz": 0.04, "el": 0.75, "lip": 1.0}),
				_k(1.10, 0.925, -0.01, -0.06, -0.34, SIP_AT, {"tilt": -1.72 + tip, "nz": 0.04, "el": 0.7, "lip": 1.0}),   # a swallow
				_k(1.36, 0.925, 0.0, 0.0, -0.08, mid, {"tilt": -0.45, "el": 0.4}),
				_k(1.65, 0.925, 0.0, 0.0, 0.0, HOLD)]
		"throw":   # lob: palm back beside the head, forward flick, follow through, recover
			var from: Vector3 = HOLD if held != null else rest
			var back := Vector3(-0.23, 1.50, 0.13)
			var aim := Vector3(0.20, 1.20, 0.30)   # the free hand points along for balance
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, from, {"l": lrest}),
				_k(0.26, 0.895, -0.03, 0.0, 0.05, back, {"l": aim, "lw": 0.7, "sy": -0.28, "py": -0.1, "el": 0.35, "fr": Vector3(-0.02, 0, -0.08)}),
				_k(0.34, 0.89, -0.03, 0.0, 0.05, back + Vector3(0, 0.02, -0.03), {"l": aim, "lw": 0.7, "sy": -0.32, "py": -0.12, "el": 0.35, "fr": Vector3(-0.02, 0, -0.08)}),
				_k(THROW_T, 0.92, 0.03, 0.07, 0.0, Vector3(-0.17, 1.62, 0.46), {"l": aim, "lw": 0.6, "sy": 0.08, "fr": Vector3(-0.02, 0, -0.08)}),
				_k(0.56, 0.92, 0.04, 0.12, -0.02, Vector3(-0.13, 1.42, 0.53), {"l": aim, "lw": 0.4, "sy": 0.18, "py": 0.08, "fr": Vector3(-0.02, 0, -0.08)}),
				_k(0.9, 0.925, 0.0, 0.0, 0.0, from, {"l": lrest})]
		"drink_cup":   # reach to the table, lift the cup, head back, tip it, lower
			var from: Vector3 = HOLD if held != null else rest
			var on_table := _over(Vector3(-0.126, table_top / model.scale.y, 0.43))
			var mid := Vector3(-0.17, 1.34, 0.33)
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, from),
				_k(CUP_T, 0.9, 0.04, 0.26, 0.14, on_table),
				_k(0.65, 0.9, 0.04, 0.26, 0.14, on_table),
				_k(0.95, 0.925, 0.0, 0.02, -0.03, mid, {"tilt": -0.2, "el": 0.5}),
				_k(1.2, 0.925, 0.0, -0.05, -0.32, SIP_AT, {"tilt": -1.1, "el": 0.75, "lip": 1.0}),
				_k(1.55, 0.925, -0.01, -0.08, -0.46, SIP_AT, {"tilt": -1.55, "nz": 0.04, "el": 0.85, "lip": 1.0}),
				_k(1.68, 0.925, -0.01, -0.08, -0.46, SIP_AT, {"tilt": -1.55, "nz": 0.04, "el": 0.85, "lip": 1.0}),
				_k(CUP_END_T, 0.925, 0.0, 0.03, 0.0, mid, {"el": 0.4}),
				_k(2.25, 0.925, 0.0, 0.0, 0.0, from)]
		"light_up":   # fetch a cigarette (appears at LIGHT_T), lighter cupped in the right hand, light, lower
			var rh: Vector3 = HOLD if held != null else rest
			var cup: Vector3 = HOLD if held != null else Vector3(-0.05, 1.525, 0.235)
			var pk := Vector3(0.14, 1.08, 0.2)
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rh, {"l": lrest}),
				_k(0.3, 0.925, 0.0, 0.03, 0.05, rh, {"l": pk, "lw": 1.0}),
				_k(0.7, 0.925, 0.0, 0.03, 0.08, rh, {"l": pk + Vector3(0, 0.03, 0.02), "lw": 1.0}),
				_k(1.05, 0.925, 0.0, 0.02, 0.1, cup, {"l": MOUTH_L, "lw": 1.0, "el": 0.5, "ll": 0.7}),
				_k(1.7, 0.925, 0.0, 0.0, 0.12, cup, {"l": MOUTH_L, "lw": 1.0, "ny": 0.05, "el": 0.5, "ll": 0.7}),
				_k(1.9, 0.925, 0.0, 0.0, 0.0, rh, {"l": CIG_HOLD, "lw": 1.0}),
				_k(2.0, 0.925, 0.0, 0.0, 0.0, rh, {"l": CIG_HOLD, "lw": 1.0})]
		"smoke_puff":   # drag, pause, hand away, head back, exhale
			var rh: Vector3 = HOLD if held != null else rest
			var away := Vector3(0.27, 1.32, 0.27)
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rh, {"l": CIG_HOLD, "lw": 1.0}),
				_k(0.5, 0.925, 0.0, 0.0, 0.03, rh, {"l": MOUTH_L, "lw": 1.0, "ll": 0.7}),
				_k(0.9, 0.925, 0.0, -0.05, -0.1, rh, {"l": MOUTH_L - Vector3(0, -0.004, 0.02), "lw": 1.0, "ll": 0.75}),
				_k(1.2, 0.925, 0.0, -0.05, -0.1, rh, {"l": MOUTH_L - Vector3(0, -0.004, 0.02), "lw": 1.0, "ll": 0.75}),
				_k(1.5, 0.925, 0.0, 0.0, -0.3, rh, {"l": away, "lw": 1.0, "ny": -0.15, "ll": 0.4}),
				_k(1.95, 0.925, 0.0, 0.0, -0.2, rh, {"l": away, "lw": 1.0, "ny": -0.15, "ll": 0.4}),
				_k(2.3, 0.925, 0.0, 0.0, 0.0, rh, {"l": CIG_HOLD, "lw": 1.0})]
		"punch":   # wind-up (shoulder back, crouch, twist), fast jab, follow through, recover
			var guard := Vector3(0.12, 1.32, 0.28)
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}),
				_k(0.22, 0.88, -0.06, 0.1, 0.0, Vector3(-0.3, 1.22, -0.05), {"sy": -0.55, "py": -0.25, "sz": 0.05, "l": guard, "lw": 0.9, "el": 0.6, "fl": Vector3(0, 0, 0.04), "fr": Vector3(-0.03, 0, -0.1)}),
				_k(PUNCH_T, 0.89, 0.09, 0.15, -0.05, Vector3(-0.04, 1.42, 0.62), {"sy": 0.55, "py": 0.28, "l": guard, "lw": 0.9, "fl": Vector3(0, 0, 0.1), "fr": Vector3(-0.03, 0, -0.1)}),
				_k(0.47, 0.89, 0.08, 0.14, -0.04, Vector3(-0.05, 1.41, 0.60), {"sy": 0.46, "py": 0.22, "l": guard, "lw": 0.9, "fl": Vector3(0, 0, 0.1), "fr": Vector3(-0.03, 0, -0.1)}),
				_k(0.75, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest, "lw": 0.0})]
		"hit":   # snap back, arms flail, stagger two steps, recover
			var w := _at * 14.0
			var wr := Vector3(sin(w), cos(w * 1.3), sin(w * 0.8)) * 0.07
			var wl := Vector3(cos(w * 1.1), sin(w * 0.9), cos(w * 1.4)) * 0.07
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}),
				_k(0.1, 0.9, -0.1, -0.38, -0.42, Vector3(-0.5, 1.3, 0.0) + wr, {"l": Vector3(0.5, 1.2, -0.02) + wl, "lw": 1.0,
					"ny": 0.5, "nz": 0.2, "sy": 0.3, "sz": 0.15, "fl": Vector3(0, 0.04, -0.12)}),
				_k(0.32, 0.86, -0.14, -0.12, -0.12, Vector3(-0.45, 1.0, -0.12) + wr, {"l": Vector3(0.45, 1.4, 0.1) + wl, "lw": 1.0,
					"ny": -0.3, "nz": -0.1, "sy": -0.25, "sz": -0.1, "fl": Vector3(0, 0, -0.12), "fr": Vector3(0, 0.07, -0.2)}),
				_k(0.62, 0.9, -0.06, 0.1, 0.1, Vector3(-0.4, 1.15, 0.15) + wr * 0.5, {"l": Vector3(0.4, 1.0, 0.15) + wl * 0.5, "lw": 0.8,
					"ny": 0.1, "fl": Vector3(0, 0, -0.12), "fr": Vector3(0, 0, -0.2)}),
				_k(0.95, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest, "lw": 0.0})]
		_:   # putdown
			return [_k(0.0, 0.925, 0.0, 0.05, 0.0, HOLD),
				_k(0.5, hip + 0.02 * low, pz, lean, -lean * 0.55, above),
				_k(RELEASE_T, hip, pz, lean, -lean * 0.55, grab),
				_k(1.05, hip + 0.02 * low, pz, lean * 0.85, -lean * 0.5, above + Vector3(-0.03, 0.02, -0.03)),
				_k(1.55 + 0.2 * low, 0.925, 0.0, 0.0, 0.0, rest)]

# Fritsch-Carlson tangent: hands flow through a key on the way, stop at extremes and holds, and never overshoot.
static func _tan(d0: float, d1: float) -> float:
	return 0.0 if d0 * d1 <= 0.0 else 2.0 * d0 * d1 / (d0 + d1)

static func _tan3(d0: Vector3, d1: Vector3) -> Vector3:
	return Vector3(_tan(d0.x, d1.x), _tan(d0.y, d1.y), _tan(d0.z, d1.z))

static func _field(k: Array, n: String, def: Vector3) -> Vector3:
	return (k[6] as Dictionary).get(n, def) if k.size() > 6 else def

static func _sample(keys: Array, t: float) -> Array:
	var last := keys.size() - 1
	t = minf(t, (keys[last] as Array)[0])
	var i := 1
	while i < last and t > (keys[i] as Array)[0]:
		i += 1
	var k0: Array = keys[i - 1]
	var k1: Array = keys[i]
	var ka: Array = keys[maxi(i - 2, 0)]
	var kb: Array = keys[mini(i + 1, last)]
	var h: float = maxf(k1[0] - k0[0], 0.001)
	var ha: float = maxf(k0[0] - ka[0], 0.001)
	var hb: float = maxf(kb[0] - k1[0], 0.001)
	var u: float = clampf((t - k0[0]) / h, 0.0, 1.0)
	var h01 := u * u * (3.0 - 2.0 * u)
	var h10 := u * (1.0 - u) * (1.0 - u) * h
	var h11 := u * u * (u - 1.0) * h
	var out := [t]
	for j in range(1, 5):
		var d: float = (k1[j] - k0[j]) / h
		out.append(lerpf(k0[j], k1[j], h01) + h10 * _tan((k0[j] - ka[j]) / ha, d) + h11 * _tan(d, (kb[j] - k1[j]) / hb))
	var p0: Vector3 = k0[5]
	var p1: Vector3 = k1[5]
	var dp := (p1 - p0) / h
	out.append(p0.lerp(p1, h01) + h10 * _tan3((p0 - (ka[5] as Vector3)) / ha, dp) + h11 * _tan3(dp, ((kb[5] as Vector3) - p1) / hb))
	var e0: Dictionary = k0[6] if k0.size() > 6 else {}
	var e1: Dictionary = k1[6] if k1.size() > 6 else {}
	var ea: Dictionary = ka[6] if ka.size() > 6 else {}
	var eb: Dictionary = kb[6] if kb.size() > 6 else {}
	var ex := {}
	for n: String in EX0:
		var def: float = EX0[n]
		if not (e0.has(n) or e1.has(n)):
			ex[n] = def
			continue
		var fa: float = e0.get(n, def)
		var fb: float = e1.get(n, def)
		var d := (fb - fa) / h
		var va: float = ea.get(n, def)
		var vb: float = eb.get(n, def)
		ex[n] = lerpf(fa, fb, h01) + h10 * _tan((fa - va) / ha, d) + h11 * _tan(d, (vb - fb) / hb)
	for n: String in ["l", "fl", "fr"]:
		if not (e0.has(n) or e1.has(n)):
			ex[n] = Vector3.ZERO
			continue
		# a palm target holds its neighbour's value; a missing foot offset means back at rest
		var fa: Vector3 = e0.get(n, e1.get(n, Vector3.ZERO) if n == "l" else Vector3.ZERO)
		var fb: Vector3 = e1.get(n, fa if n == "l" else Vector3.ZERO)
		var d := (fb - fa) / h
		ex[n] = fa.lerp(fb, h01) + h10 * _tan3((fa - _field(ka, n, fa)) / ha, d) + h11 * _tan3(d, (_field(kb, n, fb) - fb) / hb)
	out.append(ex)
	return out

# ---------------------------------------------------------------- motion + animation

func _physics_process(dt: float) -> void:
	if _leaning or staged:   # moved by whoever leads him / by the scene
		return
	if puppet:
		_net_move(dt)
		return
	var want := Vector3.ZERO if busy() else Vector3(move_dir.x, 0.0, move_dir.z)
	if _help != null:   # with somebody on the shoulder
		want = want.limit_length(0.0 if float(_help.get("arm_over")) < 0.98 else HELP_SPEED * (1.0 - 0.6 * float(_help.call("stumbling"))))
	var hv := Vector3(velocity.x, 0.0, velocity.z).move_toward(want, ACCEL * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * dt
	move_and_slide()
	if want.length() > 0.1 and not _drag_on:   # (pulling somebody he looks at them and goes backwards)
		rotation.y = lerp_angle(rotation.y, atan2(want.x, want.z), 1.0 - exp(-dt * (8.0 if _help == null else 3.5)))

func _gait(v: float) -> Array:
	var i := 0 if v < WALK_SPEED else 1
	var a: Array = GAITS[i]
	var b: Array = GAITS[i + 1]
	var w := clampf(inverse_lerp(a[0], b[0], v), 0.0, 1.0)
	var out := []
	for j in a.size():
		out.append(lerpf(a[j], b[j], w))
	return out

# Layers a palm target over what is already there for hand i (0 left, 1 right) with weight w; sw = elbow out (radians).
func _layer(tgt: Array, wt: Array, i: int, p: Vector3, w: float, sw := 0.25) -> void:
	if w <= 0.0:
		return
	w = minf(w, 1.0)
	var w0: float = wt[i]
	if w0 <= 0.0:
		tgt[i] = p
		wt[i] = w
		_sw[i] = sw
	else:
		tgt[i] = (tgt[i] as Vector3).lerp(p, w)
		wt[i] = w0 + w * (1.0 - w0)
		_sw[i] = lerpf(_sw[i], sw, w)

# Standing: the weight rests on one leg (that hip up and out, shoulders tilted back over it, the other knee loose and
# its foot a little out), changes leg now and then, with breathing and a wandering gaze. The arms hang, or for a while
# go to a hip, the pockets or fold, depending on the character. Everything repeats after TAU / IDLE_W seconds.
func _ov_idle(o: Dictionary, foot: Array, toe: Array, tgt: Array, wt: Array, w: float) -> void:
	if w <= 0.0:
		return
	var a := IDLE_W * _t
	var f1 := float(_style % 12) * 0.52
	var side := clampf(1.7 * sin(a + f1) + 0.6 * sin(3.0 * a + f1 * 2.0), -1.0, 1.0)
	side = side * (1.5 - 0.5 * side * side)
	var br := sin(4.0 * a + f1)
	o["px"] += w * (0.042 * side + 0.004 * sin(3.0 * a))
	o["pr"] += w * 0.055 * side
	o["py"] -= w * 0.09 * side
	o["hip"] -= w * 0.012
	o["pz"] += w * 0.012
	o["sz"] -= w * 0.085 * side
	o["sy"] += w * (0.10 * side + 0.03 * sin(2.0 * a + 1.0))
	o["sp"] += w * (0.015 + 0.012 * br)
	o["nz"] += w * 0.05 * side
	o["np"] += w * (0.03 * sin(2.0 * a + f1) - 0.012 * br)
	o["ny"] += w * 0.10 * sin(3.0 * a + f1 * 3.0)
	for i in 2:
		var s := 1.0 - 2.0 * i
		var f := maxf(0.0, -side * s)
		foot[i] = (foot[i] as Vector3) + w * Vector3(s * 0.03 * f, 0.03 * sin(PI * f), 0.07 * f - 0.015)
		toe[i] += w * 0.22 * f
	var u := w * smoothstep(-0.35, 0.25, sin(a + 1.3 * f1 + 2.0))
	var at := Vector3(o["px"], 0.0, o["pz"])
	match _style % 5:
		0:   # a hand on the hip
			_layer(tgt, wt, 0, at + Vector3(0.205 + 0.6 * (_lx - 0.092), 1.03, 0.045), u, 1.35)
		1:   # hands in the pockets
			for i in 2:
				_layer(tgt, wt, i, at + Vector3((1.0 - 2.0 * i) * (0.172 + 0.8 * (_lx - 0.092)), 0.925 + 0.004 * br, 0.055), u, 0.35)
		2:   # arms folded
			_layer(tgt, wt, 0, at + Vector3(-0.125, 1.175 + 0.006 * br, 0.19), u, 0.45)
			_layer(tgt, wt, 1, at + Vector3(0.125, 1.20 + 0.006 * br, 0.14), u, 0.45)
		3:   # one hand in a pocket
			_layer(tgt, wt, 0, at + Vector3(0.172 + 0.8 * (_lx - 0.092), 0.925, 0.055), u, 0.35)

# Talking: head nods/tilts, small torso shifts, and every 3-6 s a gesture with the free hand.
func _ov_talk(dt: float, o: Dictionary, tgt: Array, wt: Array) -> void:
	if _tw <= 0.0:
		_g_u = -1.0
		return
	var w := smoothstep(0.0, 1.0, _tw)
	o["np"] += w * (0.05 * sin(_t * 2.3) + 0.035 * sin(_t * 3.7 + 1.0) + 0.1 * pow(maxf(0.0, sin(_t * 1.15)), 8.0))
	o["ny"] += w * (0.14 * sin(_t * 0.8 + 2.0) + 0.05 * sin(_t * 2.9))
	o["nz"] += w * 0.05 * sin(_t * 1.4)
	o["sy"] += w * 0.05 * sin(_t * 0.7)
	o["sz"] += w * 0.025 * sin(_t * 0.9 + 1.0)
	o["px"] += w * 0.012 * sin(_t * 0.6)
	var free := 1 if held == null else (0 if held_l == null else -1)
	if _g_u >= 0.0:
		_g_u += dt / 1.7
		if _g_u >= 1.0:
			_g_u = -1.0
			_g_t = randf_range(0.6, 3.0)
	else:
		_g_t -= dt
		if _g_t <= 0.0:
			if free >= 0:
				_g_u = 0.0
				_g_kind = randi() % 5
				_g_hand = free
			else:
				_g_t = randf_range(1.0, 3.0)
	if _g_u >= 0.0:
		var e := smoothstep(0.0, 0.22, _g_u) * (1.0 - smoothstep(0.7, 1.0, _g_u))
		var c := sin(_g_u * TAU * 2.0)   # two strokes per gesture
		var p: Vector3
		var both := false
		match _g_kind:
			0: p = Vector3(-0.27 - 0.07 * _g_u, 1.15 + 0.03 * c, 0.33)              # palm up, opening outward
			1: p = Vector3(-0.20 + 0.03 * c, 1.32, 0.46)                            # points
			2: p = Vector3(-0.23, 1.17 + 0.06 * c, 0.36)                            # chops
			3:                                                                      # shrug / this big, both hands
				p = Vector3(-0.32 - 0.03 * c, 1.17 + 0.02 * c, 0.27)
				both = held == null and held_l == null
			_: p = Vector3(-0.05, 1.30 + 0.015 * c, 0.19)                           # hand to the chest: me?
		o["np"] += e * w * 0.05 * c
		o["sy"] += e * w * (0.08 if _g_hand == 1 else -0.08)
		if _g_hand == 0:
			p.x = -p.x
		_layer(tgt, wt, _g_hand, p, e * w, 0.4)
		if both:
			_layer(tgt, wt, 1 - _g_hand, Vector3(-p.x, p.y, p.z), e * w, 0.4)

# Dance at 120 BPM: MOVES change every PHRASE beats, picked from the level's set in the character's own order; the hips
# drop on every beat, head and arms ride on top. Feet stay on IK targets and hop from place to place.
func _ov_dance(o: Dictionary, foot: Array, toe: Array, tgt: Array, wt: Array, idle_f: float) -> void:
	var w := smoothstep(0.0, 1.0, _dw) * idle_f
	if w <= 0.0:
		return
	var b := (_t + _boff) * BPS * tempo
	if cheer_move != "":
		_dance_move(MOVES[cheer_move], b, w, 0.45 + 0.17 * _dlf, o, foot, toe, tgt, wt, false)
		return
	var ph := floorf(b / PHRASE)
	var into := smoothstep(0.0, 1.0, b - ph * PHRASE)   # the first beat blends over from the last move
	var amp := 0.45 + 0.17 * _dlf
	if _dw < 0.05 and dance_level > 0:   # starting: the level's own moves at once, later changes wait for the next phrase
		_lv = Vector2i(dance_level, dance_level)
		_lv_ph = ph
	elif ph != _lv_ph:
		_lv = Vector2i(_lv.y, dance_level if dance_level > 0 else _lv.y)
		_lv_ph = ph
	if into < 1.0:
		_dance_move(_pick(_lv.x, ph - 1.0), b, w * (1.0 - into), amp, o, foot, toe, tgt, wt, false)
	_dance_move(_pick(_lv.y, ph), b, w * into, amp, o, foot, toe, tgt, wt, into < 1.0)

func _pick(lv: int, ph: float) -> Dictionary:
	var set_: Array = SETS[lv]
	var i := int(ph)
	if phrases > 0:
		i = posmod(i, phrases)
	return MOVES[set_[posmod(i + _style, set_.size())]]

# Value of a per-beat table at beat b: eased, arriving on the beat.
static func _beat(k: Array, b: float) -> Variant:
	if k.size() == 1:
		return k[0]
	var i := floori(b)
	return lerp(k[posmod(i, k.size())], k[posmod(i + 1, k.size())], smoothstep(0.1, 1.0, b - i))

func _dance_move(m: Dictionary, b: float, w: float, amp: float, o: Dictionary, foot: Array, toe: Array, tgt: Array, wt: Array, over: bool) -> void:
	if w <= 0.0:
		return
	var bi := floori(b)
	var bu := smoothstep(0.1, 1.0, b - bi)
	for n: String in m:
		if o.has(n):   # a pelvis / spine / neck channel
			var k: Array = m[n]
			o[n] += w * amp * lerpf(k[posmod(bi, k.size())], k[posmod(bi + 1, k.size())], bu)
	var fr := b - floorf(b)
	var down := 0.5 + 0.5 * cos(TAU * b)      # 1 on the beat
	var nod := 0.5 + 0.5 * cos(TAU * (b - 0.08))
	var bounce: float = m.get("b", 1.0)
	o["hip"] -= w * (0.022 + bounce * (0.006 + 0.012 * _dlf) * down)
	if m.has("dip"):
		o["hip"] -= w * float(_beat(m["dip"], b))
	o["sp"] += w * 0.022 * _dlf * down
	o["np"] += w * (0.05 * maxf(_dlf - 1.0, 0.0) * nod - 0.02 * _dlf)
	var hop := 0.0
	if m.has("hop"):
		hop = maxf(0.0, sin(TAU * (fr - 0.3) / 1.2)) if fr > 0.3 and fr < 0.9 else 0.0
		o["hip"] += w * 0.10 * hop
	for i in 2:
		var s := 1.0 - 2.0 * i
		var k: Array = m.get("fl" if i == 0 else "fr", [])
		var d := Vector3.ZERO
		if not k.is_empty():
			d = _beat(k, b)
			var go: Vector3 = k[posmod(bi + 1, k.size())] - k[posmod(bi, k.size())]
			if absf(go.y) < 0.01:   # a step to the side is lifted over
				d.y += minf(go.length() * 0.35, 0.07) * sin(PI * smoothstep(0.1, 1.0, fr))
		d.y += 0.13 * hop
		foot[i] = (foot[i] as Vector3) + w * d
		toe[i] += w * (0.10 + s * 0.8 * float(_beat(m["py"], b) if m.has("py") else 0.0))
	if _dlf <= 1.0:
		return
	var aw := w * clampf(_dlf - 1.0, 0.0, 1.0)
	for i in 2:
		if (held if i == 1 else held_l) != null:
			continue
		var p: Vector3 = _beat(m["al" if i == 0 else "ar"], b)
		var pk: Array = m.get("pl" if i == 0 else "pr_", [])
		if not pk.is_empty():
			p.y += float(_beat(pk, b)) * (2.0 * down - 1.0)
		p.x += 0.6 * o["px"]
		if over and wt[i] > 0.0:   # cross-fade with the outgoing move, which already has its (1 - into) share
			var w0: float = wt[i]
			tgt[i] = (tgt[i] as Vector3).lerp(p, aw / (aw + w0))
			wt[i] = minf(w0 + aw, 1.0)
		else:
			_layer(tgt, wt, i, p, aw, 0.32)

# The pose is worked out on every second frame when far away, every fourth behind the camera (never during an action).
func _skip_frame(dt: float) -> bool:
	_lod_dt += dt
	_lod_n += 1
	if _lod_n >= 4 or _action != "" or not pose.is_empty() or _box_on or _cuffed or _carried != null or _leaning or _help != null or _drag_on or not can_process():   # (extras.gd steps a disabled rig by hand)
		return false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var d := global_position - cam.global_position
	return d.dot(cam.global_basis.z) > 1.0 or (_lod_n < 2 and d.length_squared() > LOD_DIST * LOD_DIST)

func _process(dt: float) -> void:
	if _skip_frame(dt):
		return
	dt = _lod_dt
	_lod_dt = 0.0
	_lod_n = 0
	_t += dt
	if held != null and not is_instance_valid(held):
		held = null
	if held_l != null and not is_instance_valid(held_l):
		held_l = null
	if _leaning and not is_instance_valid(_lean_to):   # the helper is gone
		_end_lean()
	if _help != null and (not is_instance_valid(_help) or _help._led != self):   # the one on the shoulder is gone
		_help = null
	var act := _action != ""
	var v: float = anim_speed if anim_speed >= 0.0 else Vector2(velocity.x, velocity.z).length() / model.scale.x
	if _leaning:
		v = _lean_speed(dt)
	elif (puppet or staged or _drag_on) and anim_speed < 0.0:
		v = _moved(dt)
	var stroll := act and puppet and _action in STROLL   # a friend sips and smokes while walking on
	_v = move_toward(_v, 0.0 if act and not stroll else v, dt * 8.0)
	var g := _gait(_v)
	var ds: float = g[2]
	_phase = fposmod(_phase + _lean_dir * dt / g[1], 1.0)
	if _leaning and _led != null and is_instance_valid(_led) and _led.is_in_group("characters"):   # in step, the inner legs together
		_phase = fposmod(float(_led.get("_phase")) + 0.5, 1.0)

	# locomotion pose: feet travel back at exactly the body speed during stance, then swing forward
	var slow := clampf(_v / WALK_SPEED, 0.0, 1.0)
	var hip_y: float = g[4] - 0.06 * slow * (1.0 - slow) + g[5] * cos(2.0 * (TAU * _phase - PI * ds))   # bob keyed to mid-stance
	var pz := 0.0
	var spine_x: float = g[6]
	var neck_x: float = -g[6] * 0.7
	var yaw: float = -g[9] * cos(TAU * _phase)
	var neck_y := sin(_t * 0.45) * 0.3 * (1.0 - clampf(_v / WALK_SPEED, 0.0, 1.0))
	var stance: float = _v * g[1] * ds
	var pitch := [0.0, 0.0]
	var toe := [0.12, 0.12]                  # feet point a little outward
	var wf := slow
	for i in 2:
		var f := fmod(_phase + 0.5 * i, 1.0)   # 0 = this foot touches down in front
		var z: float
		var y := 0.0
		if f < ds:   # heel strike, flat, push off over the ball
			var u := f / ds
			z = stance * (0.5 - u)
			pitch[i] = wf * (0.6 * smoothstep(0.6, 1.0, u) - 0.3 * (1.0 - smoothstep(0.0, 0.2, u)))
		else:
			var u := (f - ds) / (1.0 - ds)
			z = stance * (smoothstep(0.0, 1.0, u) - 0.5)
			y = g[3] * sin(PI * pow(u, 0.7))
			pitch[i] = wf * lerpf(0.6, -0.3, smoothstep(0.05, 0.85, u))
		var a: Vector3 = _rest[SIDES[i]]["A"]
		# the foot rolls about the ball (heel up) or the heel (toe up), not about the ankle
		var pt: float = pitch[i]
		var pv := 0.11 if pt > 0.0 else -0.05
		_feet[i] = Vector3(a.x * (1.0 - 0.28 * wf), ANKLE_Y * cos(pt) + pv * sin(pt) + y, z + ANKLE_Y * sin(pt) + pv * (1.0 - cos(pt)))
		if _way.y < 0.99:   # backwards or sideways: the feet travel that way
			var f3: Vector3 = _feet[i]
			_feet[i] = Vector3(f3.x + z * _way.x * 0.6, f3.y, f3.z + z * (_way.y - 1.0))
			pitch[i] = pt * (0.5 + 0.5 * _way.y)
	if _way.y < 0.99:
		spine_x *= maxf(_way.y, 0.0)

	# overlay offsets (additive) and palm targets: [left, right] with weights, layered in order of priority
	var o := {"hip": 0.0, "pz": 0.0, "sp": 0.0, "sy": 0.0, "sz": 0.0, "np": 0.0, "ny": 0.0, "nz": 0.0, "px": 0.0, "pr": 0.0, "py": 0.0}
	if wf > 0.0:   # weight over the standing leg, the other hip drops; shoulders level it out
		var ov := cos(TAU * (_phase - 0.5 * ds))
		o["px"] += wf * 0.022 * ov
		o["pr"] += wf * 0.05 * ov
		o["sz"] -= wf * 0.06 * ov
		o["nz"] += wf * 0.02 * ov
		o["np"] += wf * 0.02 * cos(2.0 * TAU * _phase)
	var foot := [Vector3.ZERO, Vector3.ZERO]
	var tgt := [Vector3.ZERO, Vector3.ZERO]
	var wt := [0.0, 0.0]
	var idle_f := 1.0 - clampf(_v / WALK_SPEED, 0.0, 1.0)
	var dw := smoothstep(0.0, 1.0, _dw) * idle_f
	_iw = move_toward(_iw, 0.0 if act or _leaning or _help != null or not pose.is_empty() or idle_f < 0.9 or _box_on or _cuffed or _carried != null else 1.0, dt * (1.6 if not act else 6.0))
	neck_y *= 1.0 - dw
	_ov_idle(o, foot, toe, tgt, wt, smoothstep(0.0, 1.0, _iw) * smoothstep(0.5, 1.0, idle_f) * (1.0 - dw) * (1.0 - _dk))
	if _drunk > 0.0 or _dk > 0.0:
		var show := _drunk
		if _leaning or _box_on or not pose.is_empty() or _action in KEYS28 or _down:
			show = 0.0
		elif act:
			show *= 0.3
		_dk = move_toward(_dk, show, dt * 0.9)
		if act:   # the feet are at rest during a keyed move
			_df = [Vector3.ZERO, Vector3.ZERO]
			_df_u = [1.0, 1.0]
		_ov_drunk(dt, o, foot, tgt, wt, wf, ds, dw)
	var beat := (_t + _boff) * BPS * tempo
	# carried things move a little with the step and the beat
	var bob := Vector3(0.0, 0.012 * cos(2.0 * TAU * _phase) * (1.0 - idle_f), 0.0) \
		+ Vector3(0.022 * sin(PI * beat), 0.028 * cos(TAU * beat) + 0.02 * _dlf, 0.012 * sin(PI * beat + 1.0)) * dw
	if held != null:   # the drink hand stays at HOLD, with a faint sway
		_layer(tgt, wt, 1, HOLD + bob + Vector3(0.9 * o["px"] + 0.2 * o["sy"] + 0.004 * sin(_t * IDLE_W * 2.0), 0.006 * sin(_t * IDLE_W * 4.0), 0.0), 1.0, 0.3)
	_cw = move_toward(_cw, 1.0 if held_l != null else 0.0, dt * 4.0)
	if _cw > 0.0:   # smoking idle: left forearm up, loosely
		var sway := Vector3(0.006 * sin(_t * 0.9), 0.008 * sin(_t * 1.3 + 1.0), 0.006 * sin(_t * 0.7))
		_layer(tgt, wt, 0, CIG_HOLD + sway + Vector3(-bob.x, bob.y, bob.z), _cw)
	_tw = move_toward(_tw, 1.0 if talking and not act and not _leaning and _help == null and not _box_on and not _cuffed and _carried == null else 0.0, dt * 3.0)
	_ov_talk(dt, o, tgt, wt)
	_dw = move_toward(_dw, 1.0 if dance_level > 0 and not act and not _leaning and _help == null and not _box_on and not _cuffed and _carried == null else 0.0, dt * 2.5)
	if dance_level > 0:
		_dlf = move_toward(_dlf, float(dance_level), dt * 2.0)
	_ov_dance(o, foot, toe, tgt, wt, idle_f)

	_bw = move_toward(_bw, 1.0 if _box_on else 0.0, dt * 6.0)
	var pp := 0.0      # pelvis pitch
	var shr := 0.0     # shoulders raised
	var act_end := INF
	var lips := 0.0    # the glass at the mouth, at the other glass
	var clink := 0.0
	var gap := 0.0
	_wrap(dt)
	if act:   # keyed action overrides the upper body; feet settle flat where they stand
		_at += dt
		if at_mouth:
			_stay_at_mouth(dt)
		var keys := _keys(_action)
		act_end = (keys[-1] as Array)[0]
		var k := _sample(keys, _at)
		var ex: Dictionary = k[6]
		hip_y = k[1] if not stroll else hip_y + (k[1] as float) - 0.925
		pz = k[2]
		spine_x = k[3]
		neck_x = k[4]
		neck_y = 0.0
		yaw = 0.0
		tgt[1] = k[5]
		wt[1] = 1.0
		_sw[1] = ex["el"]
		_layer(tgt, wt, 0, ex["l"], ex["lw"], ex["ll"])
		for n: String in ["sy", "sz", "ny", "nz", "px", "pr", "py"]:
			o[n] += ex[n]
		_tilt = ex["tilt"]
		lips = ex["lip"]
		clink = ex["meet"]
		gap = ex["gap"]
		pp = ex["pp"]
		shr = ex["shr"]
		if not stroll:
			foot = [ex["fl"], ex["fr"]]   # (_feet_from already holds the stance the action starts from)
		var w := smoothstep(0.0, 0.2 if _action in KEYS_CO else 0.3, _at)
		for i in (2 if not stroll else 0):
			var a: Vector3 = _rest[_side(1.0 - 2.0 * i)]["A"]
			_feet[i] = (_feet_from[i] as Vector3).lerp(a, w)
			pitch[i] = ex["fp"]
		if _action in KEYS28:
			_life28(o, foot, tgt, pitch, act_end)
	else:
		_tilt = 0.16 * _dk * sin(_t * 2.1)
		if not pose.is_empty():
			hip_y = pose["hip"]
			pz = pose["pz"]
			spine_x = pose["sp"]
			neck_x = pose["np"]
			neck_y = 0.0
			yaw = 0.0
			o["ny"] += pose["ny"]
			o["nz"] += pose["nz"]
			tgt = [pose["l"], pose["r"]]
			wt = [1.0, 1.0]
			_sw = [0.0, 0.0]
			toe = [0.0, 0.0]
			foot = [pose["fl"], pose["fr"]]
			pitch = pose.get("fp", pitch)
			if pose.has("sy"):   # (duo.gd: all channels)
				for n: String in ["sy", "sz", "px", "pr", "py"]:
					o[n] += pose[n]
				pp = pose["pp"]
				_sw = [pose["ll"], pose["el"]]
		elif _bw > 0.0:   # boxing: stance, guard or dizzy
			var w := smoothstep(0.0, 1.0, _bw)
			var still := 1.0 - wf
			var b := sin(_t * 7.0)
			var hip := 0.87 + 0.012 * b
			var lean := 0.14
			var nod := 0.03
			var gl := Vector3(0.105, 1.50, 0.27)
			var gr := Vector3(-0.10, 1.47, 0.24)
			var elbow := 0.2
			if _stun_on:
				var c := _t * 3.2
				hip = 0.875
				lean = 0.1 + 0.1 * sin(c * 0.7)
				nod = 0.12 + 0.12 * sin(c * 2.0)
				o["px"] += w * 0.075 * sin(c)
				o["sz"] += w * 0.17 * sin(c - 0.6)
				o["ny"] += w * 0.35 * cos(c)
				o["nz"] += w * 0.32 * sin(c)
				gl = Vector3(0.25 + 0.04 * sin(c), 0.93, 0.10)
				gr = Vector3(-0.25 + 0.04 * sin(c), 0.93, 0.10)
			elif _block_on:
				hip = 0.83
				lean = 0.24
				nod = 0.2
				gl = Vector3(0.052, 1.51, 0.27)
				gr = Vector3(-0.052, 1.50, 0.26)
				elbow = 0.0
			else:
				gl.y += 0.012 * sin(_t * 7.0 - 0.8)
				gr.y += 0.012 * sin(_t * 7.0 - 1.6)
			hip_y = lerpf(hip_y, hip, w)
			spine_x = lerpf(spine_x, lean, w)
			neck_x = lerpf(neck_x, nod, w)
			neck_y *= 1.0 - w
			yaw *= 1.0 - w
			_layer(tgt, wt, 0, gl, w, elbow)
			_layer(tgt, wt, 1, gr, w, elbow)
			foot = [(foot[0] as Vector3) + STANCE_L * w * still, (foot[1] as Vector3) + STANCE_R * w * still]
		if _carried != null and is_instance_valid(_carried):
			spine_x -= 0.07
			for i in 2:
				var s := 1.0 - 2.0 * i
				_layer(tgt, wt, i, Vector3(s * _carry_half, _carry_at.y - 0.06 + hip_y - 0.92, _carry_at.z + 0.01), 1.0, 0.55)
		if _cuffed:   # wrists together behind the back, head down
			neck_x += 0.38
			neck_y *= 0.2
			spine_x += 0.1
			for i in 2:
				var s := 1.0 - 2.0 * i
				tgt[i] = Vector3(s * 0.028 + o["px"], 0.99 + hip_y - 0.92 + o["hip"], -0.19 + pz)
				wt[i] = 1.0
				_sw[i] = 0.55
	if _co_on:
		var b := _ov_co(dt, act and not stroll, [hip_y, pz, spine_x, neck_x], o, foot, tgt, wt)
		hip_y = b[0]
		pz = b[1]
		spine_x = b[2]
		neck_x = b[3]
		neck_y *= b[4]
	if _leaning or _lw > 0.0:
		_lw = move_toward(_lw, 1.0 if _leaning and (not act or (_action in ["get_on_feet", "pull_up"] and act_end - _at < 0.5)) else 0.0, dt * 2.2)
		var b := _ov_lean([hip_y, pz, spine_x, neck_x], o, foot, tgt, wt, pitch, toe)
		hip_y = b[0]
		pz = b[1]
		spine_x = b[2]
		neck_x = b[3]
		yaw *= 1.0 - _lw
		neck_y *= 1.0 - _lw
	_pole_w = [0.0, 0.0]
	if _led != null or _lk > 0.0:
		_ov_led(dt, tgt, wt)
	if _help != null or _hw > 0.0:
		var b := _ov_help(dt, [hip_y, pz, spine_x, neck_x], o, foot, tgt, wt)
		hip_y = b[0]
		pz = b[1]
		spine_x = b[2]
		neck_x = b[3]
		neck_y *= 1.0 - _hw
	for i in 2:
		_feet[i] = (_feet[i] as Vector3) + (foot[i] as Vector3)
	if _leaning or _help != null:
		hip_y += _on_steps(dt)

	var j := joints
	j["pelvis"].position = Vector3(o["px"], hip_y + o["hip"] + PELVIS_AT.y - 0.93, pz + o["pz"])
	j["pelvis"].rotation = Vector3(pp, yaw + o["py"], o["pr"])
	j["spine"].rotation = Vector3(spine_x + o["sp"], -yaw * 1.6 + o["sy"], o["sz"])
	_neck_y = lerpf(_neck_y, neck_y, 1.0 - exp(-dt * 6.0))
	j["neck"].rotation = Vector3(neck_x + o["np"], _neck_y + o["ny"], o["nz"])
	if _snap_w > 0.0:
		_snap_w = maxf(_snap_w - dt / _snap_t, 0.0)
	var fade := smoothstep(0.0, 1.0, _snap_w)
	if fade > 0.0:
		j["pelvis"].position = (j["pelvis"].position as Vector3).lerp(_snap[0], fade)
		for n in 3:
			_fade(j[FADE[n]], _snap[n + 1], fade)
	if act and _action in KEYS28:
		_settle28()
	elif _led != null and _leaning and arm_over > 0.5:
		_head_1p(dt)
	_hips = j["pelvis"].position.y
	var pelvis_x: Transform3D = j["pelvis"].transform
	var inv := pelvis_x.affine_inverse()   # model space -> the limb's parent
	for i in 2:
		var sd := SIDES[i]
		var r: Dictionary = _rest[sd]
		var hip: Node3D = j[HIPS[i]]
		var knee: Node3D = j[KNEES[i]]
		_ik(hip, knee, r["H"], r["K"], r["A"], inv * (_feet[i] as Vector3), 1.0)
		j[ANKLES[i]].basis = (pelvis_x.basis * hip.basis * knee.basis).transposed() \
			* Basis.from_euler(Vector3(pitch[i], (1.0 - 2.0 * i) * toe[i], 0.0))
	inv = (pelvis_x * (j["spine"] as Node3D).transform).affine_inverse()

	if act and spine_x > 0.3 and not _action in KEYS11 and not _action in KEYS12 and not _action in KEYS28 and not _action in KEYS_CO:   # free hand braces on its knee while bending down
		var knee: Vector3 = model.global_transform.affine_inverse() * (j["knee_l"] as Node3D).global_position
		_layer(tgt, wt, 0, knee + Vector3(0.0, 0.07, 0.04), clampf((spine_x - 0.3) / 0.8, 0.0, 1.0))
	var grips := _gw > 0.0 and _gkind != ""
	if grips and lips > 0.0:
		tgt[1] = (tgt[1] as Vector3).lerp(_to_lips(), lips)
	if grips and clink > 0.0 and _meet != Vector3.INF:
		tgt[1] = (tgt[1] as Vector3).lerp(_to_clink(gap), clink)
	for i in 2:
		var s := 1.0 - 2.0 * i
		var r: Dictionary = _rest[SIDES[i]]
		var sh: Node3D = j[SHOULDERS[i]]
		var el: Node3D = j[ELBOWS[i]]
		sh.position = (r["S"] as Vector3) - SPINE_AT + Vector3(0, shr, 0)
		var c := cos(TAU * fmod(_phase + 0.5 * i, 1.0))   # free arm swings against its leg
		var lag := cos(TAU * fmod(_phase + 0.5 * i, 1.0) - 0.5)   # the forearm follows late
		sh.rotation = Vector3(g[7] * c + 0.05 * (1.0 - wf) + 0.12 * wf * -g[8], 0.0, s * (0.04 + 0.012 * sin(_t * IDLE_W * 4.0)) - 0.6 * o["sz"] * idle_f)
		el.rotation = Vector3(g[8] * (1.0 + 0.45 * maxf(-0.6, -lag)), 0.0, 0.0)
		var wi: float = wt[i]
		if wi > 0.001:   # reach for the target; a part weight reaches for a point between the hanging hand and the target
			var goal := inv * (tgt[i] as Vector3)
			if wi < 0.999:
				var S: Vector3 = r["S"]
				var E: Vector3 = r["E"]
				var hang := sh.position + sh.quaternion * (E - S + el.quaternion * ((r["P"] as Vector3) - E))
				var arc := 0.8 * wi * (1.0 - wi) * hang.distance_to(goal)   # swings round in front, not through the shoulder
				goal = hang.lerp(goal, wi) + Vector3(0.0, 0.0, arc)
			var fist := i == 1 and grips
			var want := goal + inv.basis * _grip_off() if fist else goal
			if fist:
				goal += _gfix
			for _turn in (2 if fist else 1):   # the wrist turns with the glass: the arm makes up for it
				_ik(sh, el, r["S"], r["E"], r["P"], goal, -1.0, s * wi * (_sw[i] as float))
				if (_pole_w[i] as float) > 0.0:   # the elbow belongs on that side
					var ax := (goal - sh.position).normalized()
					var is_ := (sh.quaternion * ((r["E"] as Vector3) - (r["S"] as Vector3))).slide(ax)
					var side := (inv.basis * (_pole[i] as Vector3)).slide(ax)
					if is_.length() > 0.005 and side.length() > 0.05:
						sh.quaternion = Quaternion(ax, is_.signed_angle_to(side, ax) * (_pole_w[i] as float)) * sh.quaternion
				if fist:
					var off := (want - _grip_now(sh, el, inv.basis).origin) * _gw
					goal += off
					_gfix = (_gfix + off).limit_length(0.4)
		if fade > 0.0:
			_fade(sh, _snap[4 + 2 * i], fade)
			_fade(el, _snap[5 + 2 * i], fade)

	var wrist_: Node3D = j["hand_r"]
	if grips:
		wrist_.basis = Basis((j["shoulder_r"] as Node3D).quaternion * (j["elbow_r"] as Node3D).quaternion).transposed() \
			* _grip_now(j["shoulder_r"], j["elbow_r"], inv.basis).basis
	elif wrist_.basis != Basis.IDENTITY:
		wrist_.basis = Basis.IDENTITY

	if _far_arm > 0.0 or (_led != null and arm_over > 0.5):
		_arm_1p()

	if act:
		if _action == "pickup" and _pending != null and _at >= GRIP_T:
			held = _pending
			_pending = null
		elif _action == "throw" and _prop != null:
			if _at >= THROW_T:
				_release_ball()
			else:
				_prop.global_position = _ball_at()
		elif _action == "drink_cup":
			if _prop == null and not _fx.has("cup") and _at >= CUP_T:
				_fx["cup"] = true
				_prop = make_item("cup")
				_prop.top_level = true
				add_child(_prop)
			elif _prop != null and _at >= CUP_END_T:
				_prop.queue_free()
				_prop = null
			if _prop != null:
				_place(_prop)
		elif _action == "putdown" and held != null and _at >= RELEASE_T:
			_carry()
			held.global_basis = Basis(Vector3.UP, rotation.y)
			held.global_position = _put_at if _put_at != Vector3.INF else Vector3(held.global_position.x, global_position.y, held.global_position.z)
			_leave(held)
			held = null
		elif _action == "grab" and _grab_kind != "" and _at >= GRAB_T:
			if held == null:   # (a puppet may have been told already)
				held = make_item(_grab_kind)
				_hang(held)
			_grab_kind = ""
		elif _action == "punch" and _punch_target != null and _at >= PUNCH_T:
			var tg := _punch_target
			_punch_target = null
			if is_instance_valid(tg) and not _echo:
				punch_landed.emit(tg)
		elif _action == "light_up":
			if held_l == null and _at >= LIGHT_T:
				held_l = make_item("cigarette")
				_hang(held_l)
			if _lighter == null and _at >= 0.8 and _at < 1.8:
				_make_lighter()
			if _lighter != null:
				var fl: Node3D = _lighter.get_node("flame")
				fl.visible = _at >= 1.1 and _at <= 1.7
				fl.scale = Vector3(0.8 + 0.5 * randf(), 0.7 + 0.7 * randf(), 1.0)
				if _at > 1.8:
					_end_fx()
			if _at >= 1.4 and held_l != null and is_instance_valid(held_l):
				(held_l.get_node("ember") as Node3D).visible = true
		elif _action == "smoke_puff":
			if held_l != null and is_instance_valid(held_l) and not held_l.has_meta("told"):   # a player's length comes from them
				if not _fx.has("was"):
					_fx["was"] = float(held_l.get_meta("sips", 6.0))
				var now := maxf(float(_fx["was"]) - clampf((_at - 0.5) / 0.7, 0.0, 1.0), 0.0)
				held_l.set_meta("sips", now)
				burn(held_l, now / 6.0)
			if not _fx.has("puff") and _at >= 1.5:
				_fx["puff"] = true
				_puff()
	if act:
		_events11()
		_events12()
		_events28()
		if _echo or _action in KEYS_CO:
			_events_co()
		if _action in STAY28 and _at >= act_end and not _fx.has("down"):
			_fx["down"] = true
			action_finished.emit(_action)
	if _carried != null and is_instance_valid(_carried):
		_carried.position = _carry_at - _carry_mid + Vector3(0, hip_y + o["hip"] - 0.92, pz)
	if _ghost > 0.0:
		_ghost_items()
	if held != null:
		_carry()
	if held_l != null and is_instance_valid(held_l):
		var rl: Dictionary = _rest["l"]
		var yaw_b := Basis(Vector3.UP, rotation.y)
		held_l.global_position = (joints["elbow_l"] as Node3D).global_transform * (rl["P"] - rl["E"] + CIG_OFF) + yaw_b * Vector3(0.0, 0.0, 0.02)
		held_l.global_basis = yaw_b * Basis(Vector3.RIGHT, -0.2)
	if act and _at >= act_end and _action != "knockdown" and not _action in STAY28:
		var done := _action
		_crossfade(0.35 if not _action in KEYS_CO else 0.2)
		_action = ""
		_end_fx()
		action_finished.emit(done)
	if _net_due:
		_net_hands()

static func _fade(n: Node3D, from: Quaternion, w: float) -> void:
	n.quaternion = n.quaternion.slerp(from, w)

func _carry() -> void:
	if _kind_of(held) == "":   # a cigarette, between the fingers
		var r: Dictionary = _rest["r"]
		var yaw_b := Basis(Vector3.UP, rotation.y)
		held.global_position = (joints["elbow_r"] as Node3D).global_transform * (r["P"] - r["E"] + CIG_OFF * Vector3(-1, 1, 1)) + yaw_b * Vector3(0.0, 0.0, 0.02)
		held.global_basis = yaw_b * Basis(Vector3.RIGHT, -0.2)
		return
	_place(held)
	var straw := held.get_node_or_null("straw") as Node3D
	if straw != null:
		straw.visible = _tilt > -0.5   # out of the way while the glass is tipped

# The thing goes where the fist is (the fist has been turned to the way it should stand, see _grip_now).
func _place(item: Node3D) -> void:
	if _gkind != _kind_of(item):
		_gkind = _kind_of(item)
		_gclosed = true
		_dress_hand()
	var x := (joints["hand_r"] as Node3D).global_transform
	var up := x.basis.z.normalized()
	var bs := Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, _tilt)
	item.global_basis = Basis(Quaternion(bs.y, up)) * bs
	item.global_position = x * _gax - up * _gh

func _make_lighter() -> void:
	_lighter = Node3D.new()
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.016, 0.05, 0.011)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.25, 0.55)
	bm.material = m
	body.mesh = bm
	_lighter.add_child(body)
	var fl := MeshInstance3D.new()
	fl.name = "flame"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.022, 0.04)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.billboard_keep_scale = true
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.albedo_color = Color(1.0, 0.72, 0.2)
	qm.material = fm
	fl.mesh = qm
	fl.position = Vector3(0.0, -0.05, 0.0)
	fl.visible = false
	_lighter.add_child(fl)
	var rr: Dictionary = _rest["r"]
	_lighter.position = rr["P"] - rr["E"]
	(joints["elbow_r"] as Node3D).add_child(_lighter)

func _puff() -> void:   # smoke.gd
	var mouth: Vector3 = (joints["neck"] as Node3D).global_transform * (Vector3(0.0, 1.634, 0.1) - NECK_AT)
	var fwd := (joints["neck"] as Node3D).global_basis.z.normalized()
	fwd.y = minf(fwd.y, 0.12)
	fwd = fwd.normalized()
	Smoke.puff(get_parent(), mouth + fwd * 0.03, fwd)

# Two-bone IK. `mid` bends (from its rest angle) about its local x (bend_sign +1 knee, -1 elbow); then `root` (rest =
# identity) turns by the shortest arc so the end point reaches `target` (space of root's parent).
func _ik(root: Node3D, mid: Node3D, a: Vector3, b: Vector3, c: Vector3, target: Vector3, bend_sign: float, swivel := 0.0) -> void:
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var to := target - root.position
	var d := clampf(to.length(), absf(l1 - l2) + 0.01, a.distance_to(c) - 0.001)   # never past the rest pose
	var rest_in := acos(clampf((a - b).normalized().dot((c - b).normalized()), -1.0, 1.0))   # the rest limb is already bent
	var bend := (rest_in - acos(clampf((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0))) * bend_sign
	mid.rotation = Vector3(bend, 0.0, 0.0)
	var end := (b - a) + Basis(Vector3.RIGHT, bend) * (c - b)
	var dir := to.normalized()
	if bend_sign > 0.0:
		root.quaternion = Quaternion(end.normalized(), dir)
	else:   # arms go by way of straight ahead: no flip overhead, and the elbow hangs down naturally
		root.quaternion = Quaternion(Vector3.BACK, dir) * Quaternion(end.normalized(), Vector3.BACK)
	if swivel != 0.0:   # turn the elbow outward around the shoulder-hand line
		root.quaternion = Quaternion(dir, swivel) * root.quaternion

# ---------------------------------------------------------------- mesh helpers

# Rings ordered along y (ring in the xz plane: [centre, rx, rz, tilt]) or, with axis_z, along z
# (ring in the xy plane: [centre, rx, ry]). Smooth normals from the ring grid; flat end caps.
static func _loft(b: Buf, rings: Array, part: int, sides := 8, axis_z := false, shape := PackedVector2Array(),
		caps := Vector2i(1, 1), two_sided := false) -> void:
	var prof := shape
	if prof.is_empty():
		for j in sides:
			var a := TAU * j / sides + PI * 0.5   # a vertex on the front centre line
			prof.append(Vector2(cos(a), sin(a)))
	var m := prof.size()
	var last := rings.size() - 1
	var P := []
	for r in rings:
		var c: Vector3 = r[0]
		var tilt: float = r[3] if r.size() > 3 else 0.0
		var ring := PackedVector3Array()
		for p in prof:
			ring.append(c + (Vector3(p.x * r[1], p.y * r[2], 0.0) if axis_z else Vector3(p.x * r[1], p.y * tilt, p.y * r[2])))
		P.append(ring)
	var N := []
	for i in rings.size():
		var nr := PackedVector3Array()
		var c: Vector3 = rings[i][0]
		for j in m:
			var along: Vector3 = P[mini(i + 1, last)][j] - P[maxi(i - 1, 0)][j]
			var around: Vector3 = P[i][(j + 1) % m] - P[i][(j + m - 1) % m]
			var nn := along.cross(around).normalized()
			if nn.dot(P[i][j] - c) < 0.0:
				nn = -nn
			nr.append(nn)
		N.append(nr)
	for i in last:
		for j in m:
			var k := (j + 1) % m
			var q: Array = [P[i][j], P[i + 1][j], P[i + 1][k], P[i][k]]
			var qn: Array = [N[i][j], N[i + 1][j], N[i + 1][k], N[i][k]]
			for sg in ([1.0, -1.0] if two_sided else [1.0]):
				b.tri(q[0], q[1], q[2], qn[0] * sg, qn[1] * sg, qn[2] * sg, part)
				b.tri(q[0], q[2], q[3], qn[0] * sg, qn[2] * sg, qn[3] * sg, part)
	for e in [[0, 1, caps.x], [last, last - 1, caps.y]]:
		if e[2] == 0:
			continue
		var c: Vector3 = rings[e[0]][0]
		var cn: Vector3 = (c - rings[e[1]][0]).normalized()
		for j in m:
			b.tri(c, P[e[0]][j], P[e[0]][(j + 1) % m], cn, cn, cn, part)

# Flat-shaded pyramid on an embedded base polygon (nose, ears).
static func _pyramid(b: Buf, base: Array, apex: Vector3, part: int) -> void:
	var c := Vector3.ZERO
	for p in base:
		c += p
	c /= base.size()
	for k in base.size():
		var p0: Vector3 = base[k]
		var p1: Vector3 = base[(k + 1) % base.size()]
		var fn := (p1 - p0).cross(apex - p0).normalized()
		if fn.dot((p0 + p1 + apex) / 3.0 - c) < 0.0:
			fn = -fn
		b.tri(p0, p1, apex, fn, fn, fn, part)

# ---------------------------------------------------------------- round 11
# Conversations, boxing, carrying, arrest and the see-through look. Keyed moves use the same keyframes as above
# (_keys11); the stance, guard, dizziness, carrying and cuffs are layered over idle / walk in _process.

signal blow(move: String, side: int)   # box(): the fist is at the target now (not sent if another move cut it off)
signal gripped                         # pull_in(): the hand has closed on the target's arm
var template := {}                     # what setup() was given, so a look can be copied

const STRIKE_T := 0.12                 # box(): from the end of the wind-up to the contact
const KEYS11 := ["pull_in", "hand_over", "shrug", "laugh", "threaten", "cuff",
	"jab", "hook", "uppercut", "dodge", "box_hit", "knockdown", "get_up", "victory"]
const STANCE_L := Vector3(0.04, 0.0, 0.14)     # left foot forward, right foot back
const STANCE_R := Vector3(-0.05, 0.0, -0.13)
const PULL_GRIP := 0.55

var _box_on := false
var _block_on := false
var _stun_on := false
var _down := false
var _cuffed := false
var _bw := 0.0               # stance weight
var _bside := 1              # side of the current punch / dodge / hit
var _bwind := 0.08
var _bcue := 0.0
var _bhead := false
var _mate: Node3D            # pull_in / cuff: who
var _step_from := Vector3.ZERO
var _step_to := Vector3.ZERO
var _carried: Node3D
var _carry_at := Vector3.ZERO
var _carry_mid := Vector3.ZERO
var _carry_half := 0.16
var _ghost := 0.0

# ---------------- conversation one-shots

# Drops whatever it is doing for a move that someone is waiting on.
func _force(a: String, from := 0.0) -> void:
	_end_fx()
	_pending = null
	_grab_kind = ""
	_punch_target = null
	_start(a, from)

func pull_in(target: Node3D) -> void:   # steps in, grabs the target's arm (gripped), tugs them round, lets go
	if _down or target == null:
		return
	_mate = target
	face(target.global_position)
	_step_from = global_position
	var away := global_position - target.global_position
	away.y = 0.0
	_step_to = global_position
	if away.length() > 0.62:
		_step_to = global_position - away.normalized() * minf(away.length() - 0.62, 0.9)
	_force("pull_in")

func hand_over() -> void:   # holds the right hand out to give / take something
	if not busy():
		_start("hand_over")

func shrug() -> void:
	if not busy():
		_start("shrug")

func laugh() -> void:
	if not busy():
		_start("laugh")

func threaten() -> void:   # chest out, finger jab
	if not busy():
		_start("threaten")

# World point on the target's upper arm that the right hand closes on.
func _arm_point() -> Vector3:
	var mine := model.global_transform * Vector3(-0.3, 1.3, 0.3)
	if _mate.get("joints") is Dictionary and not (_mate.get("joints") as Dictionary).is_empty():
		var jt: Dictionary = _mate.get("joints")
		var best := Vector3.ZERO
		var bd := INF
		for sd: String in SIDES:
			var p: Vector3 = (jt["shoulder_" + sd] as Node3D).global_position.lerp((jt["elbow_" + sd] as Node3D).global_position, 0.6)
			if p.distance_to(mine) < bd:
				bd = p.distance_to(mine)
				best = p
		return best + (mine - best).normalized() * 0.05
	var to := _mate.global_position - global_position
	to.y = 0.0
	var right := Vector3.UP.cross(to.normalized())   # my right when facing them
	return _mate.global_position + right * -0.21 + Vector3(0, 1.2, 0) - to.normalized() * 0.04

# ---------------- boxing

func box_stance(on: bool) -> void:
	_box_on = on
	if not on:
		_block_on = false
		_stun_on = false

# Cuts off the move before it.
func _box_start(a: String) -> void:
	_end_fx()
	_pending = null
	_grab_kind = ""
	_punch_target = null
	_echo = _net_in
	_action = a
	_at = 0.0
	_fx = {}
	velocity.x = 0.0
	velocity.z = 0.0
	for i in 2:
		_feet_from[i] = _rest[SIDES[i]]["A"]
	_crossfade(0.07)
	_tell(a)

# move "jab" / "hook" / "uppercut", side -1 left / 1 right (their own), head: aimed high. `wind` = seconds of readable
# wind-up; blow(move, side) fires exactly wind + STRIKE_T after the call, then the arm recovers in about 0.3 s.
# cue > 0: `cue` s before the strike the fist cocks further back, so a long held wind-up shows when it lets go.
func box(move: String, side: int, wind := 0.08, head := false, cue := 0.0) -> void:
	if _down or not move in ["jab", "hook", "uppercut"]:
		return
	_stun_on = false
	_bside = 1 if side >= 0 else -1
	_bwind = maxf(wind, 0.02)
	_bcue = cue
	_bhead = head
	_box_start(move)

func box_break() -> void:   # a feint: the wind-up is dropped, back to the guard, no blow
	if _action in ["jab", "hook", "uppercut"]:
		_cut(0.12)

func dodge(side: int) -> void:   # slip to that side and back, 0.5 s
	if _down:
		return
	_stun_on = false
	_bside = 1 if side >= 0 else -1
	_box_start("dodge")

func block(on: bool) -> void:
	_block_on = on and not _down
	if _block_on and _action in KEYS11:
		_stun_on = false
		_cut(0.08)

func box_hit(side: int, head: bool) -> void:   # short flinch, no knockback
	if _down:
		return
	_bside = 1 if side >= 0 else -1
	_bhead = head
	_box_start("box_hit")

func stunned(on: bool) -> void:   # dizzy loop
	_stun_on = on and not _down
	if _stun_on:
		_block_on = false
		_crossfade(0.2)
		if _action in KEYS11:
			_cut(0.2)

func knockdown() -> void:   # falls on the back and stays there
	if _down:
		return
	_stun_on = false
	_block_on = false
	_box_start("knockdown")
	_down = true

func get_up() -> void:   # back to the stance, 1.2 s
	if _down:
		_down = false
		_box_start("get_up")

func victory() -> void:
	if not _down:
		_stun_on = false
		_block_on = false
		_box_start("victory")

# ---------------- carrying, arrest, ghost

func carry(node: Node3D) -> void:   # held in both arms in front (null: nothing; the old node is freed)
	if _carried != null and is_instance_valid(_carried) and _carried != node:
		_carried.queue_free()
	_carried = node
	if held != null:
		held.visible = node == null
	if node == null:
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	model.add_child(node)
	node.transform = Transform3D.IDENTITY
	var box := AABB()
	var first := true
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for m: MeshInstance3D in meshes:
		if m.mesh == null:
			continue
		var x := Transform3D.IDENTITY
		var n: Node3D = m
		while n != node:
			x = n.transform * x
			n = n.get_parent() as Node3D
		var b := x * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	_carry_mid = box.get_center()
	_carry_half = clampf(box.size.x * 0.5 + 0.015, 0.09, 0.27)
	_carry_at = Vector3(0.0, 1.07, 0.14 + clampf(box.size.z * 0.5, 0.04, 0.3))
	node.position = _carry_at - _carry_mid

func cuff(target: Node3D) -> void:   # stands behind the target and cuffs it, about 1.5 s
	if _down or target == null:
		return
	_mate = target
	var fwd: Vector3 = -target.global_basis.z
	if target.get("model") is Node3D:
		fwd = (target.get("model") as Node3D).global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_step_from = global_position
	_step_to = target.global_position - fwd * 0.48
	_step_to.y = global_position.y
	rotation.y = atan2(fwd.x, fwd.z)
	_force("cuff")

func set_cuffed(on: bool) -> void:   # hands behind the back, also while walking
	if on == _cuffed:
		return
	_cuffed = on
	_crossfade(0.3)

static var _ghost_sh: Shader

static func ghost_shader() -> Shader:
	if _ghost_sh == null:
		_ghost_sh = Shader.new()
		_ghost_sh.code = SHADER.code.replace("shader_type spatial;", "shader_type spatial;\n#define GHOST")
	return _ghost_sh

func set_ghost(amount: float) -> void:   # 0 solid .. 1 invisible, ordered dither
	_ghost = clampf(amount, 0.0, 1.0)
	var sh := ghost_shader() if _ghost > 0.0 else SHADER
	if mat.shader != sh:
		mat.shader = sh
	mat.set_shader_parameter("ghost", _ghost)
	_ghost_items()

func _ghost_items() -> void:   # hand-held things have their own materials
	for item: Variant in [held, held_l, _carried]:
		if item == null or not is_instance_valid(item):
			continue
		for m: GeometryInstance3D in (item as Node).find_children("*", "GeometryInstance3D", true, false):
			m.transparency = _ghost

# ---------------- timing of the keyed moves (called every frame of an action)

func _events11() -> void:
	match _action:
		"jab", "hook", "uppercut":
			if not _fx.has("blow") and _at >= _bwind + STRIKE_T - 0.001:
				_fx["blow"] = true
				if not _echo:
					blow.emit(_action, _bside)
		"pull_in", "cuff":
			var u := smoothstep(0.0, 1.0, _at / 0.42)
			var p := _step_from.lerp(_step_to, u)
			if not _echo:   # (a mirrored one is moved by net_to)
				global_position.x = p.x
				global_position.z = p.z
			if _action == "pull_in":
				if not _fx.has("grip") and _at >= PULL_GRIP:
					_fx["grip"] = true
					if not _echo:
						gripped.emit()
			elif not _fx.has("cuff") and _at >= 1.05:
				_fx["cuff"] = true
				if not _echo and is_instance_valid(_mate) and _mate.has_method("set_cuffed"):
					_mate.call("set_cuffed", true)
		"knockdown":
			if not _fx.has("down") and _at >= 1.0:
				_fx["down"] = true
				action_finished.emit("knockdown")

# A boxing key: the stance's feet, `r` / `l` = right and left palm (model space).
static func _bk(t: float, hip: float, sp: float, nk: float, r: Vector3, l: Vector3, ex := {}) -> Array:
	var e := {"l": l, "lw": 1.0, "fl": STANCE_L, "fr": STANCE_R, "el": 0.2, "ll": 0.2}
	e.merge(ex, true)
	return [t, hip, float(e.get("pz", 0.0)), sp, nk, r, e]

# A punching key written for the right arm; mirrored for the left (the feet stay as they are).
func _pk(t: float, hip: float, sp: float, nk: float, p: Vector3, out: float, sy: float, sz: float, px := 0.0) -> Array:
	var guard := Vector3(0.09, 1.51, 0.25)
	if _bside > 0:
		return _bk(t, hip, sp, nk, p, guard, {"el": out, "sy": sy, "py": sy * 0.35, "sz": sz, "px": px, "pz": 0.0})
	var m := Vector3(-1, 1, 1)
	return _bk(t, hip, sp, nk, guard * m, p * m, {"ll": out, "sy": -sy, "py": -sy * 0.35, "sz": -sz, "px": -px})

func _keys11(a: String) -> Array:
	var rest: Vector3 = _rest["r"]["P"]
	var lrest: Vector3 = _rest["l"]["P"]
	var rh: Vector3 = HOLD if held != null else rest
	var gl := Vector3(0.105, 1.50, 0.27)
	var gr := Vector3(-0.10, 1.47, 0.24)
	match a:
		"jab", "hook", "uppercut":
			var w := _bwind
			var hit := w + STRIKE_T
			var at_y := 1.60 if _bhead else 1.28
			var set_t := minf(w * 0.55, 0.22)   # the wind-up is reached early and held: a readable tell
			var keys := [_bk(0.0, 0.87, 0.14, 0.03, gr, gl)]
			var load: Array
			var strike: Array
			var follow: Array
			if a == "jab":   # shoulder dips, fist cocks at the cheek
				load = [0.85, 0.14, 0.05, Vector3(-0.19, 1.50, 0.04), 1.0, -0.42, 0.24, -0.02]
				strike = [0.87, 0.2 if _bhead else 0.32, 0.02, Vector3(-0.02, at_y, 0.72), 0.1, 0.48, 0.02, 0.0]
				follow = strike
			elif a == "hook":   # arm swings out wide, the torso twists away
				load = [0.86, 0.1, 0.0, Vector3(-0.68, 1.42, -0.02), 1.5, -0.85, 0.08, -0.05]
				strike = [0.87, 0.16, 0.02, Vector3(0.04, at_y - 0.04, 0.50), 1.55, 0.6, -0.06, 0.05]
				follow = [0.87, 0.16, 0.02, Vector3(0.22, at_y - 0.1, 0.36), 1.45, 0.75, -0.08, 0.06]
			else:   # deep crouch with the fist low
				load = [0.66, 0.42, -0.3, Vector3(-0.33, 0.78, 0.16), 0.6, -0.4, 0.26, -0.05]
				strike = [0.93, -0.02, -0.02, Vector3(-0.06, at_y - 0.04, 0.48), 0.25, 0.35, -0.04, 0.02]
				follow = [0.945, -0.1, -0.1, Vector3(-0.08, at_y + 0.22, 0.34), 0.35, 0.45, -0.08, 0.02]
			var key := func(t: float, v: Array) -> Array: return _pk(t, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7])
			keys.append(key.call(set_t, load))
			if _bcue > 0.0 and w - _bcue - set_t > 0.005:   # the release cue: hips drop, fist further back
				var back := Vector3(-0.08, -0.08, -0.2) if a == "uppercut" else Vector3(-0.14, 0.16, -0.16)
				var coil := [load[0] - 0.08, load[1], load[2], load[3] + back, load[4], load[5] * 1.45, load[6], load[7]]
				keys.append(key.call(w - _bcue, load))
				keys.append(key.call(w - _bcue + 0.09, coil))
				keys.append(key.call(w, coil))
			elif w - set_t > 0.005:
				keys.append(key.call(w, load))
			if a == "hook":   # the fist travels round, not straight
				keys.append(_pk(w + STRIKE_T * 0.55, 0.865, 0.14, 0.02, Vector3(-0.46, at_y - 0.04, 0.46), 1.55, -0.1, 0.0))
			keys.append(key.call(hit, strike))
			keys.append(key.call(hit + 0.09, follow))
			keys.append(_bk(hit + 0.32, 0.87, 0.14, 0.03, gr, gl))
			return keys
		"dodge":
			var s := float(_bside)
			var ex := {"px": -s * 0.19, "sz": s * 0.5, "nz": -s * 0.2, "sy": s * 0.2}
			return [_bk(0.0, 0.87, 0.14, 0.03, gr, gl),
				_bk(0.14, 0.81, 0.24, 0.05, gr + Vector3(-s * 0.2, -0.1, 0), gl + Vector3(-s * 0.2, -0.1, 0), ex),
				_bk(0.3, 0.81, 0.24, 0.05, gr + Vector3(-s * 0.2, -0.1, 0), gl + Vector3(-s * 0.2, -0.1, 0), ex),
				_bk(0.5, 0.87, 0.14, 0.03, gr, gl)]
		"box_hit":
			var s := float(_bside)   # the side of theirs that was struck: the head / body gives way from it
			var mid: Array
			if _bhead:
				mid = _bk(0.08, 0.87, -0.16, -0.42, gr + Vector3(-0.1, -0.06, -0.04), gl + Vector3(0.1, -0.06, -0.04),
					{"ny": s * 0.45, "nz": -s * 0.28, "sy": s * 0.25, "sz": -s * 0.1, "pz": -0.04})
			else:
				mid = _bk(0.08, 0.82, 0.55, 0.15, gr + Vector3(0, -0.28, 0), gl + Vector3(0, -0.28, 0), {"sy": s * 0.2, "pz": -0.06})
			return [_bk(0.0, 0.87, 0.14, 0.03, gr, gl), mid, _bk(0.35, 0.87, 0.14, 0.03, gr, gl)]
		"knockdown", "get_up":
			var flat := {"pp": -1.55, "pz": -0.2, "fl": Vector3(0.13, 0.028, 0.66), "fr": Vector3(-0.15, 0.028, 0.60),
				"fp": -1.35, "ny": 0.4, "nz": 0.1, "el": 0.3, "ll": 0.3}
			var lr := Vector3(-0.70, 0.08, -0.93)   # arms flung out nearly straight, else the elbows go into the floor
			var ll := Vector3(0.77, 0.08, -0.62)
			if a == "knockdown":
				return [_bk(0.0, 0.87, 0.14, 0.03, gr, gl),
					_bk(0.16, 0.86, -0.32, -0.4, Vector3(-0.45, 1.42, 0.12), Vector3(0.45, 1.46, 0.1), {"pp": -0.18, "pz": -0.08}),
					_bk(0.42, 0.55, -0.12, -0.2, Vector3(-0.55, 1.05, -0.1), Vector3(0.55, 1.15, -0.15),
						{"pp": -0.8, "pz": -0.2, "fl": Vector3(0.08, 0.04, 0.3), "fr": Vector3(-0.1, 0, 0.1), "fp": -0.4}),
					_bk(0.66, 0.13, 0.0, -0.1, lr, ll, flat),
					_bk(0.76, 0.18, 0.04, 0.2, lr + Vector3(0, 0.08, 0), ll + Vector3(0, 0.08, 0), flat),   # a bounce
					_bk(0.9, 0.125, 0.0, 0.10, lr, ll, flat),
					_bk(1.0, 0.125, 0.0, 0.10, lr, ll, flat)]
			return [_bk(0.0, 0.125, 0.0, 0.10, lr, ll, flat),
				_bk(0.35, 0.2, 0.42, 0.2, Vector3(-0.36, 0.06, -0.42), Vector3(0.36, 0.06, -0.42),
					{"pp": -0.75, "pz": -0.2, "fl": Vector3(0.09, 0, 0.46), "fr": Vector3(-0.12, 0, 0.22), "fp": -0.2}),
				_bk(0.7, 0.5, 0.75, -0.35, Vector3(-0.28, 0.45, 0.18), Vector3(0.22, 0.66, 0.32), {"pz": -0.1}),
				_bk(1.2, 0.87, 0.14, 0.03, gr, gl)]
		"victory":
			var keys := [_bk(0.0, 0.87, 0.14, 0.03, gr, gl)]
			for i in 4:
				var up := Vector3(-0.30, 1.93, 0.08) if i % 2 == 0 else Vector3(-0.34, 1.74, 0.16)
				keys.append(_bk(0.3 + 0.32 * i, 0.93 if i % 2 == 0 else 0.875, -0.1, -0.22, up, up * Vector3(-1, 1, 1),
					{"fl": Vector3(0.07, 0, 0.03), "fr": Vector3(-0.07, 0, -0.02), "el": 0.45, "ll": 0.45}))
			keys.append(_bk(1.6, 0.87, 0.14, 0.03, gr, gl) if _box_on else _k(1.6, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest, "lw": 0.0}))
			return keys
		"pull_in":
			var grab := Vector3(-0.2, 1.2, 0.55)
			if is_instance_valid(_mate):
				grab = model.global_transform.affine_inverse() * _arm_point()
			elif _echo and _give_at != Vector3.INF:
				grab = model.global_transform.affine_inverse() * _give_at
			var tug := Vector3(-0.3, grab.y - 0.04, grab.z - 0.28)
			var come := Vector3(0.24, 1.1, 0.24)
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rh, {"l": lrest}),
				_k(0.22, 0.9, 0.0, 0.08, -0.03, Vector3(-0.3, 1.3, 0.22), {"l": come, "lw": 0.4, "sy": -0.2, "el": 0.5, "fl": Vector3(0, 0.08, 0.12)}),
				_k(0.42, 0.9, 0.04, 0.12, -0.05, grab + Vector3(-0.03, 0.04, -0.07), {"l": come, "lw": 0.5, "sy": 0.2, "fl": Vector3(0, 0, 0.16)}),
				_k(PULL_GRIP, 0.895, 0.05, 0.13, -0.05, grab, {"l": come, "lw": 0.5, "sy": 0.25, "fl": Vector3(0, 0, 0.16)}),
				_k(0.68, 0.895, 0.05, 0.13, -0.05, grab, {"l": come, "lw": 0.5, "sy": 0.25, "fl": Vector3(0, 0, 0.16)}),
				_k(0.88, 0.87, -0.09, -0.08, -0.06, tug, {"l": come, "lw": 0.8, "sy": -0.45, "py": -0.2, "el": 0.7, "ny": 0.2, "fl": Vector3(0, 0, 0.12), "fr": Vector3(-0.03, 0, -0.12)}),
				_k(1.04, 0.875, -0.08, -0.07, -0.06, tug, {"l": come, "lw": 0.8, "sy": -0.42, "py": -0.2, "el": 0.7, "ny": 0.2, "fl": Vector3(0, 0, 0.12), "fr": Vector3(-0.03, 0, -0.12)}),
				_k(1.4, 0.925, 0.0, 0.0, 0.0, rh, {"l": lrest, "lw": 0.0})]
		"cuff":
			var wr := Vector3(-0.05, 0.99, 0.32)
			var wl := Vector3(0.05, 0.99, 0.32)
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}),
				_k(0.4, 0.9, 0.0, 0.2, 0.2, wr + Vector3(-0.12, 0.08, -0.06), {"l": wl + Vector3(0.12, 0.08, -0.06), "lw": 1.0, "fl": Vector3(0.05, 0, 0.08)}),
				_k(0.65, 0.89, 0.02, 0.3, 0.25, wr, {"l": wl, "lw": 1.0, "fl": Vector3(0.05, 0, 0.08)}),
				_k(0.85, 0.89, 0.02, 0.3, 0.25, wr + Vector3(-0.02, 0.07, 0), {"l": wl, "lw": 1.0, "fl": Vector3(0.05, 0, 0.08)}),
				_k(1.05, 0.89, 0.02, 0.32, 0.25, wr, {"l": wl, "lw": 1.0, "sy": 0.06, "fl": Vector3(0.05, 0, 0.08)}),
				_k(1.25, 0.9, 0.0, 0.2, 0.15, wr + Vector3(0, -0.02, -0.02), {"l": wl + Vector3(0, -0.02, -0.02), "lw": 1.0, "fl": Vector3(0.05, 0, 0.08)}),
				_k(1.55, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest, "lw": 0.0})]
		"hand_over":
			var out := Vector3(-0.11, 1.14, 0.56)
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rh),
				_k(0.4, 0.915, 0.02, 0.1, 0.02, out, {"sy": 0.2}),
				_k(1.15, 0.915, 0.02, 0.1, 0.06, out, {"sy": 0.2}),
				_k(1.6, 0.925, 0.0, 0.0, 0.0, rh)]
		"shrug":
			var r := Vector3(-0.44, 1.20, 0.24)
			var e := {"l": r * Vector3(-1, 1, 1), "lw": 1.0, "nz": 0.22, "shr": 0.055, "el": 0.15, "ll": 0.15}
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rh, {"l": lrest}),
				_k(0.35, 0.925, -0.01, -0.06, 0.05, r, e),
				_k(0.95, 0.925, -0.01, -0.06, 0.05, r + Vector3(0, 0.02, 0), e),
				_k(1.4, 0.925, 0.0, 0.0, 0.0, rh, {"l": lrest, "lw": 0.0})]
		"laugh":
			var belly := Vector3(-0.03, 1.10, 0.19)
			var keys := [_k(0.0, 0.925, 0.0, 0.0, 0.0, rh, {"l": lrest})]
			for i in 6:   # shakes: head back, then nodding down
				var up := i % 2 == 0
				keys.append(_k(0.25 + 0.22 * i, 0.91 if up else 0.89, -0.02, -0.16 if up else 0.04, -0.42 if up else -0.18, belly,
					{"l": Vector3(0.3, 1.0 if up else 0.97, 0.18), "lw": 1.0, "sz": 0.05 if i < 3 else -0.05, "shr": 0.035 if up else 0.0}))
			keys.append(_k(1.9, 0.925, 0.0, 0.0, 0.0, rh, {"l": lrest, "lw": 0.0}))
			return keys
		_:   # threaten
			var back := Vector3(-0.22, 1.36, 0.2)
			var jab := Vector3(-0.07, 1.46, 0.66)
			var fist := Vector3(0.34, 0.98, -0.06)
			var keys := [_k(0.0, 0.925, 0.0, 0.0, 0.0, rh, {"l": lrest})]
			var i := 0
			for t: float in [0.3, 0.48, 0.7, 0.88, 1.2]:
				var poke := i % 2 == 1 or i == 4
				keys.append(_k(t, 0.92, 0.06 if poke else 0.02, 0.06 if poke else -0.14, -0.06, jab if poke else back,
					{"l": fist, "lw": 1.0, "sy": 0.3 if poke else -0.15, "el": 0.3 if poke else 0.9, "ll": 0.6, "shr": 0.02,
					"fl": Vector3(0.05, 0, 0.14), "fr": Vector3(-0.07, 0, -0.04)}))
				i += 1
			keys.append(_k(1.7, 0.925, 0.0, 0.0, 0.0, rh, {"l": lrest, "lw": 0.0}))
			return keys

# ---------------------------------------------------------------- round 12
# One-shots like the others: busy() while they run, action_finished(name) at the end. Their props live in _prop, so
# anything that interrupts them (_end_fx) removes them too.

const KEYS12 := ["puke", "knock", "shot", "wipe", "embarrassed"]
var _wipe_secs := 2.0

func puke() -> void:   # bent over, hands on the knees, two heaves, wipes the mouth (3 s)
	if busy():
		return
	_start("puke")

func _make_puke() -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 36
	p.lifetime = 0.45
	p.direction = Vector3(0, -0.4, 1)
	p.spread = 9.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0, -7.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var q := BoxMesh.new()
	q.size = Vector3(0.028, 0.035, 0.028)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.52, 0.60, 0.18)
	q.material = m
	p.mesh = q
	_prop = p
	_prop.top_level = true
	add_child(p)

func knock() -> void:   # three raps with the right fist at door height; face the door first
	if not busy():
		_start("knock")

func shot() -> void:   # a small glass out for the clink, head back, down, shudder
	if busy():
		return
	_start("shot")

func wipe(secs := 2.0) -> void:   # crouches and wipes the floor in front for `secs`
	if busy():
		return
	_wipe_secs = maxf(secs, 1.4)
	_start("wipe")

func _make_rag() -> void:
	_prop = MeshInstance3D.new()   # the rag
	var bm := BoxMesh.new()
	bm.size = Vector3(0.17, 0.025, 0.13)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.68, 0.80)
	bm.material = m
	(_prop as MeshInstance3D).mesh = bm
	_prop.top_level = true
	_prop.visible = false
	add_child(_prop)

func embarrassed() -> void:   # straightens the clothes, scratches the neck, looks away
	if not busy():
		_start("embarrassed")

func _keys12(a: String) -> Array:
	var rest: Vector3 = _rest["r"]["P"]
	var lrest: Vector3 = _rest["l"]["P"]
	var m := Vector3(-1, 1, 1)
	var start := _k(0.0, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest})
	match a:
		"puke":
			var kn := Vector3(-0.13, 0.57, 0.17)
			var keys := [start]
			for k: Array in [[0.55, 0.79, 0.95, 0.15], [0.92, 0.75, 1.2, -0.25], [1.22, 0.75, 1.17, -0.2], [1.45, 0.8, 0.9, 0.2],
					[1.68, 0.75, 1.22, -0.28], [1.96, 0.75, 1.18, -0.2], [2.2, 0.8, 0.85, 0.3]]:
				keys.append(_k(k[0], k[1], -0.12, k[2], k[3], kn, {"l": kn * m, "lw": 1.0, "el": 0.7, "ll": 0.7}))
			var mouth := Vector3(-0.07, 1.57, 0.19)
			keys.append(_k(2.6, 0.915, -0.01, 0.12, 0.12, mouth, {"l": lrest, "el": 0.7}))
			keys.append(_k(2.85, 0.92, 0.0, 0.08, 0.05, mouth + Vector3(0.14, -0.01, 0.0), {"l": lrest, "ny": -0.2, "el": 0.5}))
			keys.append(_k(3.25, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}))
			return keys
		"knock":
			var back := Vector3(-0.15, 1.42, 0.30)
			var door := Vector3(-0.11, 1.43, 0.55)
			var keys := [start, _k(0.35, 0.925, 0.0, 0.02, 0.0, back, {"sy": -0.1, "el": 0.45})]
			for i in 3:
				keys.append(_k(0.48 + 0.27 * i, 0.92, 0.02, 0.05, 0.02, door, {"sy": 0.1, "el": 0.35}))
				keys.append(_k(0.62 + 0.27 * i, 0.925, 0.0, 0.02, 0.0, back + Vector3(0, 0, 0.06), {"el": 0.45}))
			keys.append(_k(1.6, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}))
			return keys
		"shot":
			var low := Vector3(-0.17, 1.12, 0.28)
			var out := Vector3(-0.09, 1.42, 0.52)
			var keys := [_k(0.0, 0.925, 0.0, 0.0, 0.0, low),
				_k(0.3, 0.915, 0.0, 0.03, 0.03, low + Vector3(0, -0.04, -0.02)),
				_k(0.65, 0.93, 0.02, 0.02, -0.05, out, {"sy": 0.15, "el": 0.35}),
				_k(0.77, 0.93, 0.03, 0.04, -0.05, out + Vector3(0.02, 0.0, 0.05), {"sy": 0.2, "tilt": 0.12, "el": 0.35}),
				_k(1.05, 0.925, 0.0, 0.0, 0.0, Vector3(-0.14, 1.42, 0.30), {"tilt": -0.2, "el": 0.5}),
				_k(1.3, 0.92, -0.02, -0.14, -0.55, SIP_AT, {"tilt": -1.9, "el": 0.8, "lip": 1.0}),
				_k(1.55, 0.92, -0.02, -0.14, -0.55, SIP_AT, {"tilt": -1.9, "el": 0.8, "lip": 1.0}),
				_k(1.85, 0.91, 0.0, 0.12, 0.2, low, {"shr": 0.05})]
			for i in 4:   # shudder
				var s := 1.0 if i % 2 == 0 else -1.0
				keys.append(_k(1.98 + 0.11 * i, 0.91, 0.0, 0.1, 0.18, low, {"ny": s * 0.28, "nz": s * 0.14, "sy": -s * 0.09, "shr": 0.05}))
			keys.append(_k(2.65, 0.925, 0.0, 0.0, 0.0, rest))
			return keys
		"wipe":
			var secs := _wipe_secs
			var kn := Vector3(0.15, 0.56, 0.22)
			var down := {"l": kn, "lw": 1.0, "ll": 0.7, "fr": Vector3(-0.02, 0, -0.12)}
			var keys := [start]
			var n := maxi(roundi((secs - 0.9) / 0.22), 2)
			for i in n + 1:   # the rag goes round in front of the feet
				var u := float(i) / float(n)
				var at := Vector3(-0.24 if i % 2 == 0 else 0.02, 0.06, 0.38 + (0.06 if i % 4 < 2 else -0.04))
				var e := down.duplicate()
				e["sy"] = 0.18 if i % 2 == 0 else -0.12
				keys.append(_k(lerpf(0.5, secs - 0.4, u), 0.5, -0.13, 1.25, -0.45, at, e))
			keys.append(_k(secs, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}))
			return keys
		_:   # embarrassed
			var hi := Vector3(-0.14, 1.04, 0.17)
			var lo := Vector3(-0.14, 0.91, 0.18)
			var keys := [start]
			var i := 0
			for t: float in [0.35, 0.58, 0.8, 1.05]:
				var p := hi if i % 2 == 0 else lo
				keys.append(_k(t, 0.92, 0.0, 0.08 if i % 2 == 0 else 0.03, 0.35, p, {"l": p * m, "lw": 1.0, "el": 0.6, "ll": 0.6}))
				i += 1
			var nape := Vector3(-0.09, 1.55, -0.10)
			var look := {"l": lrest, "ny": 0.75, "nz": -0.14, "sy": 0.18, "el": 0.95}
			keys.append(_k(1.5, 0.925, 0.0, 0.02, 0.12, nape, look))
			for j in 4:
				keys.append(_k(1.66 + 0.16 * j, 0.925, 0.0, 0.02, 0.12, nape + Vector3(0.03 if j % 2 == 0 else -0.01, 0.02, 0.0), look))
			keys.append(_k(2.5, 0.925, 0.0, 0.0, 0.08, nape, look))
			keys.append(_k(3.0, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}))
			return keys

func _events12() -> void:
	if _prop == null:
		return
	match _action:
		"puke":
			var p := _prop as CPUParticles3D
			p.global_position = (joints["neck"] as Node3D).global_transform * (LIP - NECK_AT)
			p.global_rotation = Vector3(0, rotation.y, 0)
			p.emitting = (_at > 0.88 and _at < 1.25) or (_at > 1.64 and _at < 1.98)
		"shot":
			_place(_prop)
			if _at > 2.3:
				_prop.visible = false
		"wipe":
			_prop.visible = _at > 0.4 and _at < _wipe_secs - 0.35
			_prop.global_position = _palm() + Vector3(0, -0.03, 0)
			_prop.global_rotation = Vector3(0, rotation.y, 0)

# ---------------------------------------------------------------- shocked onlookers
const KEYS13 := ["shock_head", "shock_mouth", "shock_back"]
var _gasp_t := 1.0

# kind "head" (hands on the head), "mouth" (hands before the mouth), "back" (a step back); held for `secs`.
func gasp(kind: String, secs := 1.0) -> void:
	if busy() or _down or not ("shock_" + kind) in KEYS13:
		return
	_gasp_t = maxf(secs, 0.3)
	_start("shock_" + kind)

func _keys13(a: String) -> Array:
	var rest: Vector3 = _rest["r"]["P"]
	var lrest: Vector3 = _rest["l"]["P"]
	var from: Vector3 = HOLD if held != null else rest
	var r := Vector3(-0.17, 1.71, 0.05)
	var sp := -0.09
	var nk := -0.14
	var pz := -0.02
	var ex := {"el": 1.15, "ll": 1.15, "shr": 0.04, "nz": 0.07}
	if a == "shock_mouth":
		r = Vector3(-0.045, 1.55, 0.19)
		sp = -0.05
		nk = -0.04
		ex = {"el": 0.3, "ll": 0.3, "shr": 0.06}
	elif a == "shock_back":
		r = Vector3(-0.37, 1.24, 0.28)
		sp = -0.15
		nk = -0.08
		pz = -0.2
		ex = {"el": 0.7, "ll": 0.7, "shr": 0.03, "fl": Vector3(0.04, 0, -0.2), "fr": Vector3(-0.06, 0, -0.3)}
	ex["l"] = r * Vector3(-1, 1, 1)
	ex["lw"] = 1.0
	if held != null:   # the bottle stays where it is
		r = HOLD
	return [_k(0.0, 0.925, 0.0, 0.0, 0.0, from, {"l": lrest}),
		_k(0.2, 0.9, pz, sp * 1.4, nk * 1.4, r, ex),
		_k(0.4, 0.91, pz, sp, nk, r, ex),
		_k(0.4 + _gasp_t, 0.91, pz, sp, nk, r, ex),
		_k(0.8 + _gasp_t, 0.925, 0.0, 0.0, 0.0, from, {"l": lrest, "lw": 0.0})]

# ---------------------------------------------------------------- round 28: drunk guests
# set_drunk() is an overlay over idle / walk / talk; lie_down(), sit_up(), sit_wall() are keyed moves that stay in their
# last pose (busy() all the while) and live on there (_life28); get_on_feet() ends all three. lean_on() is an overlay too:
# the owner moves the body, the legs follow how far it really went. Each reports action_finished(name) once.

const KEYS28 := ["lie_down", "sit_up", "sit_wall", "get_on_feet", "pull_up"]
const STAY28 := ["lie_down", "sit_up", "sit_wall"]
# lean_on(who): `who` (the player or a Character) pulls them up by the left wrist, then has that arm over the shoulders. The
# owner moves both bodies (jobs/fresh_air_job.gd) and sets `arm_over`: 0 = held by the wrist in front of them .. 1 = the arm lies
# over the shoulders. The helper's own arms, back and knees come by themselves (_ov_help). Metres, the helper's own axes:
const LEAN_AT := {"side": 0.39, "forward": 0.07, "yaw": 0.10}   # where the body belongs, turned in toward them
const LEAN_WRIST := Vector3(-0.20, 1.295, 0.165)   # the wrist on the far shoulder: side, height, forward (times their height)
# the same for the player, further out, where the camera (1.6 m) sees the hand and the head only at the edge
const LEAN_AT_1P := {"side": 0.48, "forward": 0.14, "yaw": 0.30}
const LEAN_WRIST_1P := Vector3(-0.24, 1.50, 0.37)
const HELP_SPEED := 0.95
const PULL_T := 2.3
const LIE_BACK := 1.02                         # floor needed behind / in front of the body origin when lying (m)
const LIE_FRONT := 0.85

var _drunk := 0.0            # set_drunk
var _dk := 0.0               # what shows of it now
var _df := [Vector3.ZERO, Vector3.ZERO]        # where the feet have staggered to, off their normal place
var _df_from := [Vector3.ZERO, Vector3.ZERO]
var _df_to := [Vector3.ZERO, Vector3.ZERO]
var _df_u := [1.0, 1.0]                        # progress of a foot's step, 1 = planted
var _leaning := false
var _lean_to: Node3D
var _lw := 0.0
var _led: Node3D             # who has him by the wrist
var _lk := 0.0
var arm_over := 0.0
var _help: CharacterBody3D   # the other way round: whom this one is helping
var _hw := 0.0
var _pole := [Vector3.ZERO, Vector3.ZERO]   # where the elbows point (model space) ...
var _pole_w := [0.0, 0.0]                   # ... and how much
var floor_at := Callable()   # world point -> height of the step there, NAN where the floor is flat
var _step := [0.0, 0.0]
var _hips := 0.93            # how high the hips are just now
var _stum := 1.0             # 0..1 a stumble, 1 = none
var _led_at := Vector3.ZERO
var _far_arm := 0.0
var _nudge := Vector3.INF
var _help_at := [Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 0.0]   # palms, low, arm_over, stumbling
var _lean_last := Vector3.ZERO
var _lean_v := 0.0
var _lean_dir := 1.0         # -1 walking backwards
var _flop := 1.0             # -1: mirrored
var _from28 := ""            # get_on_feet: from which pose
var _wall := 0.3             # sit_wall: distance of the wall behind (model units)
var _turn_to := INF
var _parts28 := []           # pelvis and chest: [node, centre, half size], see _extent
var _thumb: MeshInstance3D

func set_drunk(k: float) -> void:   # 0 sober .. 1 can hardly stand
	_drunk = 0.0 if template.has("kid") else clampf(k, 0.0, 1.0)   # never a child

func lie_down() -> void:   # the knees give way, onto the bottom, over backwards (2 s); stays
	if _down or template.has("kid") or _action in ["lie_down", "sit_wall", "pull_in", "cuff"]:
		return
	_end_lean()
	drop_cigarette()
	_ko = false
	if _action == "sit_up" or (_action == "pull_up" and _at < 1.7):   # only over backwards again
		_force("lie_down", 1.3)
		return
	_flop = 1.0 if _style % 2 == 0 else -1.0
	_force("lie_down")
	_turn_to = _free_yaw()

func sit_up() -> void:   # from lying: up on the bottom, stays there swaying (1.6 s)
	if _action == "lie_down":
		_force("sit_up")

func sit_wall() -> void:   # slides down the wall behind; stands with the back to it
	if _down or template.has("kid") or _action in ["lie_down", "sit_up", "sit_wall", "pull_in", "cuff"]:
		return
	_end_lean()
	drop_cigarette()
	_wall = 1.0
	for y: float in [0.45, 1.1]:
		_wall = minf(_wall, _ray(Vector3(0, y, 0), Vector3.FORWARD, 1.0))
	_wall = 0.3 if _wall > 0.9 else _wall
	_wall = clampf(_wall / model.scale.x, 0.12, 0.9)
	_force("sit_wall")

func get_on_feet() -> void:   # heavy, 1.6 s (from lying 2.1 s)
	if _down or _action in STAY28:
		_from28 = "lie_down" if _down else _action
		_down = false
		_force("get_on_feet")

# `target` takes him by the wrist and pulls him up from the floor ("pull_up", PULL_T s), then the arm goes over their
# shoulders (`arm_over`); null = let go. The owner moves and turns the body, on the floor too.
func lean_on(target: Node3D) -> void:
	if target == null or template.has("kid"):
		_end_lean()
		free_wrist()
		return
	if _action in STAY28 or _down:
		_from28 = "lie_down" if _down else _action
		_down = false
		_force("pull_up")
		arm_over = 0.0
		_nudge = Vector3.INF
	elif not _leaning and not _action in ["get_on_feet", "pull_up"]:
		_end_fx()
		_cut(0.3)
	if not _leaning:
		_lean_last = global_position
		_lean_v = 0.0
	_leaning = true
	_lean_to = target
	_led = target
	_stum = 1.0
	if target.is_in_group("characters"):
		target.set("_help", self)
	velocity = Vector3.ZERO

func free_wrist() -> void:   # the wrist is free again (sit_wall alone keeps it: eased down by the arm)
	_led = null

func stumble() -> void:   # both of them, 0.8 s
	_stum = 0.0

func stumbling() -> float:   # 0..1
	return sin(PI * _stum) if _stum < 1.0 else 0.0

func low() -> float:   # 0 on the feet .. 1 on the floor
	return 1.0 - smoothstep(0.16, 0.86, _hips)

# Global transform of the drunk's body beside the target. side / forward: another place than LEAN_AT (doors).
static func lean_spot(target: Node3D, side: float = LEAN_AT["side"], forward: float = LEAN_AT["forward"]) -> Transform3D:
	var fwd := _ahead(target)
	var b := Basis(Vector3.UP, atan2(fwd.x, fwd.z) + float(LEAN_AT["yaw"] if target.is_in_group("characters") else LEAN_AT_1P["yaw"]))
	return Transform3D(b, target.global_position + fwd.cross(Vector3.UP) * side + fwd * forward)

# Where the helper holds the wrist (world): in front of them, over their head, on their far shoulder.
func grip_point() -> Vector3:
	var at := _led.global_position
	var person := _led.is_in_group("characters")
	var h: float = (_led.get("model") as Node3D).scale.y if person else 1.0
	var to := global_position - at
	to.y = 0.0
	to = to.normalized() if to.length() > 0.05 else _ahead(_led)
	var f := _ahead(_led)
	var w := LEAN_WRIST if person else LEAN_WRIST_1P
	var front := at + to * 0.42 + to.cross(Vector3.UP) * -0.03 + Vector3(0, lerpf(1.16, 0.62, low()), 0)
	var far := at + (f.cross(Vector3.UP) * w.x + Vector3(0, w.y, 0) + f * w.z) * h
	var top := at + Vector3(0, 2.25 * h, 0) + f * 0.10 + f.cross(Vector3.UP) * (0.0 if person else -0.25)
	return front.lerp(top, arm_over).lerp(top.lerp(far, arm_over), arm_over)

func grip_axis() -> Vector3:   # along the forearm to the hand there
	var f := _ahead(_led)
	var to := _led.global_position - global_position
	to.y = 0.0
	var front := to.normalized() * 0.9 + Vector3(0, 0.35, 0)
	var r := f.cross(Vector3.UP)
	var far := r * 0.10 + Vector3(0, -0.80, 0) + f * 0.55 if _led.is_in_group("characters") else r * 0.42 + Vector3(0, -0.34, 0) + f * 0.84
	return front.normalized().lerp(far.normalized(), arm_over).normalized()

func wrist() -> Transform3D:   # the left one as it is: origin, and z = along the forearm to the hand
	var el: Node3D = joints["elbow_l"]
	var v: Vector3 = (_rest["l"]["P"] as Vector3) - (_rest["l"]["E"] as Vector3)
	var z := (el.global_basis * v).normalized()
	return Transform3D(Basis(z.cross(Vector3.RIGHT).normalized(), z.cross(z.cross(Vector3.RIGHT)).normalized(), z), el.global_transform * (v * 0.74))

static func _ahead(n: Node3D) -> Vector3:   # characters face +z, the player -z
	var f := n.global_basis.z if n.is_in_group("characters") else -n.global_basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.001 else Vector3.FORWARD

func _end_lean() -> void:
	if _leaning:
		_leaning = false
		_lean_to = null
		_lean_dir = 1.0
		velocity = Vector3.ZERO

# Free distance from a point (own axes, metres) along a direction in the world's solid things.
func _ray(from: Vector3, dir: Vector3, length: float) -> float:
	if not is_inside_tree():
		return length
	var at := global_transform * from
	var q := PhysicsRayQueryParameters3D.create(at, at + global_basis * dir * length, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return length if hit.is_empty() else at.distance_to(hit["position"])

# The heading nearest to the present one with room to lie down in.
func _free_yaw() -> float:
	var h := model.scale.x
	var best := rotation.y
	var most := -INF
	for n in 12:
		var a := floorf((n + 1) * 0.5) * (TAU / 12.0) * (1.0 if n % 2 == 0 else -1.0)
		var b := Basis(Vector3.UP, a)
		var back := 1.0
		var front := 1.0
		for x: float in [-0.25, 0.0, 0.25]:
			back = minf(back, _ray(b * Vector3(x, 0.3, 0), b * Vector3.FORWARD, LIE_BACK * h) / (LIE_BACK * h))
			front = minf(front, _ray(b * Vector3(x, 0.3, 0), b * Vector3.BACK, LIE_FRONT * h) / (LIE_FRONT * h))
		var good := 3.0 * back + 2.0 * front - 0.12 * absf(a)
		if good > most + 0.001:
			most = good
			best = rotation.y + a
		if n == 0 and back > 0.99 and front > 0.99:
			break
	return best

# How far hips and chest reach in a direction of model space, whatever the build.
func _extent(d: Vector3) -> float:
	if _parts28.is_empty():
		for n: String in ["pelvis", "spine"]:
			var mi: MeshInstance3D
			for c: Node in (joints[n] as Node3D).get_children():
				if c is MeshInstance3D:
					mi = c
					break
			var bb := mi.mesh.get_aabb()
			var mid := bb.get_center() + mi.position
			var half := bb.size * 0.5
			if n == "pelvis" and int(template.get("leg_style", 0)) == 6:   # the skirt gives way
				mid = Vector3(0, 0.012, 0)
				half = Vector3(half.x, 0.118, 0.115)
			_parts28.append([joints[n], mid, half])
	var x: Transform3D = (joints["pelvis"] as Node3D).transform
	var far := -INF
	for p: Array in _parts28:
		if p[0] == joints["spine"]:
			x = x * (joints["spine"] as Node3D).transform
		var l := x.basis.transposed() * d
		var h: Vector3 = p[2]
		far = maxf(far, (x * (p[1] as Vector3)).dot(d) + absf(l.y) * h.y + Vector2(l.x * h.x, l.z * h.z).length())
	return far

# The body rests on the floor (and against the wall), neither in it nor above it.
func _settle28() -> void:
	var pelvis: Node3D = joints["pelvis"]
	var low := -_extent(Vector3.DOWN)
	pelvis.position.y -= low if low < 0.0 else low * (1.0 - smoothstep(0.03, 0.10, low))
	var wall := _action == "sit_wall" or (_action in ["get_on_feet", "pull_up"] and _from28 == "sit_wall")
	if wall:
		var gap := _wall - _extent(Vector3.FORWARD)
		pelvis.position.z -= gap if gap < 0.0 else gap * (1.0 - smoothstep(0.03, 0.12, gap)) * (1.0 if _action == "sit_wall" else 0.0)
	var neck: Node3D = joints["neck"]
	var skull := pelvis.transform * (joints["spine"] as Node3D).transform * neck.transform * Vector3(0, 0.185, -0.012)
	var in_floor := 0.112 - skull.y
	if wall:
		in_floor = maxf(in_floor, 0.112 - (skull.z + _wall))
	if in_floor > 0.0:
		neck.rotation.x += minf(in_floor / 0.19, 0.6)

func _belly_y() -> float:   # palm height on the belly when lying on the back
	var c: Array = _parts28[1] if not _parts28.is_empty() else [null, Vector3(0, 0, 0.01), Vector3(0, 0, 0.12)]
	return 2.0 * (c[2] as Vector3).z + 0.035

# Mirrors keys left / right.
static func _mirror(keys: Array) -> Array:
	var m := Vector3(-1, 1, 1)
	for k: Array in keys:
		var e: Dictionary = k[6].duplicate()
		var r: Vector3 = k[5]
		k[5] = (e["l"] as Vector3) * m
		e["l"] = r * m
		var fl: Vector3 = e.get("fl", Vector3.ZERO)
		e["fl"] = (e.get("fr", Vector3.ZERO) as Vector3) * m
		e["fr"] = fl * m
		var el: float = e.get("el", 0.25)
		e["el"] = e.get("ll", 0.25)
		e["ll"] = el
		for n: String in ["sy", "sz", "ny", "nz", "px", "pr", "py"]:
			if e.has(n):
				e[n] = -float(e[n])
		k[6] = e
	return keys

# A key of these moves: both palms given.
static func _fk(t: float, hip: float, pz: float, sp: float, nk: float, r: Vector3, l: Vector3, ex := {}) -> Array:
	var e := {"l": l, "lw": 1.0}
	e.merge(ex, true)
	return [t, hip, pz, sp, nk, r, e]

func _keys28(a: String) -> Array:
	var rest: Vector3 = _rest["r"]["P"]
	var lrest: Vector3 = _rest["l"]["P"]
	# lying: on the back, one arm flung out past the head, the other hand on the belly, one knee up
	var lie := func(t: float) -> Array:
		return _fk(t, 0.125, -0.15, 0.0, -0.08, Vector3(-0.02, _belly_y(), -0.36), Vector3(0.56, 0.065, -0.92),
			{"pp": -1.55, "sz": -0.10, "ny": 0.35, "nz": 0.12, "el": 0.5, "ll": 0.2, "fl": Vector3(0.12, 0.035, 0.68), "fr": Vector3(-0.07, 0.0, 0.30), "fp": -1.25})
	# sitting: knees up, an arm on one of them, the other hand props behind
	var sit := func(t: float) -> Array:
		return _fk(t, 0.13, -0.15, 0.30, 0.26, Vector3(-0.36, 0.06, -0.36), Vector3(0.16, 0.50, 0.30),
			{"pp": -0.14, "sz": 0.08, "nz": -0.15, "ll": 0.5, "fl": Vector3(0.05, 0, 0.42), "fr": Vector3(-0.08, 0, 0.36)})
	var z0 := -_wall + 0.12
	var slump := func(t: float) -> Array:
		return _fk(t, 0.13, z0, 0.10, 0.62, Vector3(-0.33, 0.085, z0 + 0.12), Vector3(0.13, 0.235, z0 + 0.34),
			{"pp": -0.10, "sz": 0.05, "nz": -0.14, "ll": 0.45, "fl": Vector3(0.07, 0.035, z0 + 0.80), "fr": Vector3(-0.07, 0, z0 + 0.46), "fp": -1.1})
	match a:
		"lie_down":
			if _ko:
				var ko := _keys_ko(rest, lrest)
				ko.append(lie.call(2.1))
				return _mirror(ko) if _flop < 0.0 else ko
			var keys := [_fk(0.0, 0.925, 0.0, 0.0, 0.0, rest, lrest),
				_fk(0.3, 0.90, 0.03, 0.14, -0.1, Vector3(-0.44, 1.02, 0.18), Vector3(0.48, 1.16, 0.10), {"px": 0.06, "sz": -0.18, "nz": -0.25}),
				_fk(0.62, 0.89, -0.03, -0.10, -0.2, Vector3(-0.52, 1.28, 0.10), Vector3(0.42, 0.98, 0.22), {"px": -0.06, "sz": 0.16, "nz": 0.3}),
				_fk(1.0, 0.50, -0.14, 0.42, 0.35, Vector3(-0.42, 0.72, 0.22), Vector3(0.44, 0.80, 0.18), {"px": -0.02, "fl": Vector3(0.03, 0, 0.05), "fr": Vector3(-0.03, 0, 0.0)}),
				_fk(1.22, 0.14, -0.17, 0.36, 0.30, Vector3(-0.42, 0.08, -0.20), Vector3(0.44, 0.10, -0.22), {"pp": -0.2, "fl": Vector3(0.06, 0, 0.34), "fr": Vector3(-0.05, 0, 0.24)}),
				_fk(1.42, 0.14, -0.17, 0.22, -0.12, Vector3(-0.44, 0.10, -0.24), Vector3(0.46, 0.14, -0.26), {"pp": -0.32, "nz": 0.1, "fl": Vector3(0.08, 0, 0.40), "fr": Vector3(-0.06, 0, 0.26)}),
				_fk(1.86, 0.13, -0.15, 0.05, 0.1, Vector3(-0.42, 0.42, -0.42), Vector3(0.52, 0.34, -0.88), {"pp": -1.5, "fl": Vector3(0.11, 0.16, 0.62), "fr": Vector3(-0.07, 0.05, 0.32), "fp": -1.0}),
				lie.call(2.1)]
			return _mirror(keys) if _flop < 0.0 else keys
		"sit_up":   # one try that fails, then up
			var keys := [lie.call(0.0),
				_fk(0.4, 0.13, -0.15, 0.40, 0.45, Vector3(-0.38, 0.07, -0.46), Vector3(0.48, 0.10, -0.62), {"pp": -1.2, "fl": Vector3(0.12, 0.04, 0.66), "fr": Vector3(-0.07, 0, 0.32), "fp": -1.2}),
				_fk(0.68, 0.13, -0.15, 0.12, 0.05, Vector3(-0.38, 0.07, -0.46), Vector3(0.50, 0.08, -0.66), {"pp": -1.42, "nz": 0.2, "fl": Vector3(0.12, 0.10, 0.66), "fr": Vector3(-0.07, 0, 0.32), "fp": -1.2}),
				_fk(1.2, 0.13, -0.15, 0.50, -0.05, Vector3(-0.37, 0.06, -0.38), Vector3(0.30, 0.34, 0.12), {"pp": -0.3, "nz": -0.2, "fl": Vector3(0.07, 0, 0.50), "fr": Vector3(-0.08, 0, 0.36), "fp": -0.3}),
				sit.call(1.6)]
			return _mirror(keys) if _flop < 0.0 else keys
		"sit_wall":
			return [_fk(0.0, 0.925, 0.0, 0.0, 0.0, rest, lrest),
				_fk(0.4, 0.88, z0 * 0.9, 0.0, -0.12, Vector3(-0.34, 0.90, z0 + 0.04), Vector3(0.34, 0.88, z0 + 0.04), {"pp": -0.06, "fl": Vector3(0.05, 0, 0.12), "fr": Vector3(-0.05, 0, 0.08)}),
				_fk(1.05, 0.50, z0, 0.02, 0.10, Vector3(-0.38, 0.56, z0 + 0.08), Vector3(0.36, 0.60, z0 + 0.14), {"pp": -0.06, "nz": 0.15, "fl": Vector3(0.06, 0, z0 + 0.58), "fr": Vector3(-0.06, 0, z0 + 0.46)}),
				_fk(1.5, 0.13, z0, 0.06, -0.15, Vector3(-0.36, 0.08, z0 + 0.08), Vector3(0.24, 0.30, z0 + 0.30), {"pp": -0.10, "nz": 0.1, "fl": Vector3(0.07, 0.02, z0 + 0.78), "fr": Vector3(-0.07, 0, z0 + 0.46), "fp": -0.8}),
				slump.call(2.1)]
		"pull_up":   # facing the helper, hanging on the left arm: hauled up to sit, off the floor, back down, then up
			var first: Array = lie.call(0.0) if _from28 == "lie_down" else (slump.call(0.0) if _from28 == "sit_wall" else sit.call(0.0))
			if _flop < 0.0 and _from28 != "sit_wall":
				_mirror([first])
			return [first,
				_fk(0.42, 0.125, -0.15, 0.10, -0.50, Vector3(-0.34, 0.06, -0.46), Vector3(0.20, 0.62, -0.10), {"pp": -1.30, "nz": 0.15, "fl": Vector3(0.09, 0.0, 0.58), "fr": Vector3(-0.07, 0, 0.34), "fp": -0.6}),
				_fk(0.90, 0.13, -0.17, 0.42, 0.40, Vector3(-0.33, 0.06, -0.22), Vector3(0.06, 0.70, 0.34), {"pp": -0.12, "nz": -0.15, "sy": -0.2, "fl": Vector3(0.05, 0, 0.36), "fr": Vector3(-0.07, 0, 0.28)}),
				_fk(1.18, 0.34, -0.26, 0.55, -0.30, Vector3(-0.36, 0.30, -0.10), Vector3(0.04, 0.84, 0.36), {"sz": 0.10, "nz": 0.25, "sy": -0.3, "fl": Vector3(0.05, 0, 0.26), "fr": Vector3(-0.07, 0, 0.16)}),
				_fk(1.36, 0.13, -0.24, 0.22, 0.60, Vector3(-0.36, 0.06, -0.30), Vector3(0.05, 0.72, 0.30), {"pp": -0.18, "sz": -0.08, "nz": -0.25, "fl": Vector3(0.06, 0.03, 0.28), "fr": Vector3(-0.08, 0, 0.18), "fp": -0.2}),
				_fk(1.52, 0.13, -0.22, 0.30, 0.45, Vector3(-0.36, 0.06, -0.26), Vector3(0.05, 0.74, 0.34), {"pp": -0.10, "nz": -0.2, "fl": Vector3(0.06, 0, 0.26), "fr": Vector3(-0.08, 0, 0.16)}),
				_fk(1.88, 0.62, -0.20, 0.70, 0.10, Vector3(-0.34, 0.62, 0.16), Vector3(0.03, 1.0, 0.36), {"sy": -0.3, "sz": 0.08, "nz": 0.2, "fl": Vector3(0.04, 0, 0.12), "fr": Vector3(-0.05, 0, 0.02), "el": 0.5}),
				_fk(PULL_T, 0.90, 0.03, 0.28, 0.50, Vector3(-0.36, 0.86, 0.20), Vector3(0.05, 1.2, 0.36), {"sy": -0.2, "nz": -0.25, "px": 0.02})]
	# get_on_feet
	var keys := []
	var t := 0.0
	if _from28 == "lie_down":
		keys.append(lie.call(0.0))
		t = 0.55
	keys.append(slump.call(t) if _from28 == "sit_wall" else sit.call(t))
	keys.append_array([
		_fk(t + 0.42, 0.40, -0.13, 1.02, -0.45, Vector3(-0.20, 0.07, 0.36), Vector3(0.20, 0.09, 0.32), {"fl": Vector3(0.05, 0, 0.06), "fr": Vector3(-0.05, 0, 0.0), "el": 0.4, "ll": 0.4}),
		_fk(t + 0.85, 0.68, -0.15, 0.92, -0.2, Vector3(-0.15, 0.56, 0.18), Vector3(0.38, 0.62, 0.24), {"px": 0.03, "nz": 0.2, "fl": Vector3(0.05, 0, 0.06), "fr": Vector3(-0.05, 0, 0.0), "el": 0.6}),
		_fk(t + 1.22, 0.92, 0.0, -0.14, -0.12, Vector3(-0.48, 1.12, 0.08), Vector3(0.46, 1.20, 0.12), {"px": 0.05, "sz": -0.14, "nz": -0.2, "fl": Vector3(0.05, 0, 0.06)}),
		_fk(t + 1.55, 0.925, 0.0, 0.0, 0.0, rest, lrest)])
	return _mirror(keys) if _flop < 0.0 and _from28 != "sit_wall" else keys

# What goes on while he stays down. t = seconds since the pose was reached. Hands and feet: index 0 left, 1 right.
func _life28(o: Dictionary, foot: Array, tgt: Array, pitch: Array, end: float) -> void:
	var m := _flop if _action != "sit_wall" else 1.0
	var a := 1 if m > 0.0 else 0          # the hand and foot written as "right"
	pitch[a] = 0.0                        # that knee is up, its foot flat
	var t := _at - end
	if t <= 0.0 or _action == "get_on_feet":
		return
	var e := smoothstep(0.0, 1.0, t)
	var br := sin(t * 1.7)
	o["sp"] += e * 0.018 * br
	if _action == "lie_down":
		o["ny"] += e * m * 0.45 * (cos(t * 0.42) - 1.0)     # the head rolls from side to side
		var u := fmod(t + 1.0 + float(_style % 4), 10.0)     # an arm goes up after something, gives up, drops
		var up := smoothstep(5.8, 7.0, u) * (1.0 - smoothstep(8.6, 8.85, u)) if not _ko else 0.0
		tgt[a] = (tgt[a] as Vector3) + Vector3(0, e * 0.010 * br, 0)
		tgt[a] = (tgt[a] as Vector3).lerp(Vector3(m * (-0.20 + 0.09 * sin(t * 3.1)), 0.70 + 0.03 * sin(t * 4.3), -0.50 + 0.05 * sin(t * 2.2)), up)
		o["np"] += 0.32 * up
		var k := fmod(t + 2.0, 6.3)                          # a foot kicks in his sleep
		if k > 5.6:
			var f := sin((k - 5.6) / 0.7 * TAU * 1.5) * sin((k - 5.6) / 0.7 * PI)
			foot[1 - a] = (foot[1 - a] as Vector3) + Vector3(m * 0.04 * f, 0.05 * absf(f), 0.0)
			pitch[1 - a] = (pitch[1 - a] as float) + 0.3 * f
		return
	# sitting: the head sinks, he pulls himself together
	var n := fmod(t, 5.2)
	var nod := smoothstep(0.6, 4.2, n) * (1.0 - smoothstep(4.25, 4.5, n))
	o["np"] += e * (0.30 * nod - 0.10)
	if _action == "sit_up":
		o["sz"] += e * 0.11 * sin(t * 1.3)
		o["nz"] += e * 0.16 * sin(t * 1.3 - 0.7)
		o["sp"] += e * 0.07 * sin(t * 0.9)
		return
	o["nz"] += e * 0.10 * sin(t * 0.8)
	var th := smoothstep(2.6, 3.3, t) * (1.0 - smoothstep(5.3, 5.6, t))   # "all good"
	if th > 0.0:
		var z := -_wall + 0.12
		tgt[1] = (tgt[1] as Vector3).lerp(Vector3(-0.21 + 0.015 * sin(t * 4.0), 0.62 + 0.02 * sin(t * 5.3), z + 0.50), th)
		o["np"] -= th * (0.45 + 0.30 * nod)
	if _thumb == null and th > 0.0:
		_make_thumb()
	if _thumb != null:
		_thumb.visible = th > 0.5

func _make_thumb() -> void:   # the hands are flat: a fist's worth of knuckles and a thumb for the one time it is needed
	_thumb = MeshInstance3D.new()
	var p: Vector3 = _rest["r"]["P"]
	var b := Buf.new()
	_loft(b, [[p + Vector3(0, 0, 0.030), 0.017, 0.019], [p + Vector3(0, 0, 0.085), 0.016, 0.018], [p + Vector3(0, -0.004, 0.125), 0.011, 0.012]],
		HAND, 5, true)
	_thumb.mesh = b.mesh()
	_thumb.material_override = mat
	_thumb.position = -(_rest["r"]["E"] as Vector3)
	(joints["elbow_r"] as Node3D).add_child(_thumb)

func _events28() -> void:
	if _turn_to != INF:
		rotation.y = lerp_angle(rotation.y, _turn_to, 1.0 - exp(-get_process_delta_time() * 6.0 * minf(_at * 3.0, 1.0)))
		if _at > 1.1 or _action != "lie_down":
			_turn_to = INF
	if held != null and _action in STAY28 and _at > 0.6 and _ko:   # slips out of the hand
		_let_fall(held)
		held = null
	elif held != null and _action in STAY28 and _at > 1.2:   # the drink ends up on the floor beside him
		var at := held.global_position
		held.global_basis = Basis(Vector3.UP, rotation.y)
		held.global_position = Vector3(at.x, global_position.y, at.z)
		_leave(held)
		held = null

# Unsteady on the feet: the weight wanders off, the feet come after it late, the head later still. Feet only move while
# they are lifted (standing) or swinging anyway (walking), so they do not slide.
func _ov_drunk(dt: float, o: Dictionary, foot: Array, tgt: Array, wt: Array, wf: float, ds: float, dance: float) -> void:
	var k := _dk
	var f := float(_style) * 0.37
	var a := _t * 1.25 + f
	var sway := func(x: float) -> Vector3:
		return Vector3((sin(x) + 0.5 * sin(x * 0.43 + f) + 0.25 * sin(x * 2.3)) / 1.45, 0.0, (sin(x * 0.71 + 1.0 + f) + 0.5 * sin(x * 1.63)) / 1.4)
	var amp := Vector3(0.15, 0.0, 0.12) * k * (1.0 - 0.6 * dance)
	var c: Vector3 = (sway.call(a) as Vector3) * amp
	var late: Vector3 = sway.call(a - 0.55)
	var late2: Vector3 = sway.call(a - 1.0)
	var walking := wf > 0.35
	var stepping := (_df_u[0] as float) < 1.0 or (_df_u[1] as float) < 1.0
	for i in 2:
		var s := 1.0 - 2.0 * i
		if walking:
			var ph := fmod(_phase + 0.5 * i, 1.0)
			if ph < ds:
				_df_u[i] = 1.0
			else:
				if (_df_u[i] as float) >= 1.0:   # lifts off: where to this time
					_df_from[i] = _df[i]
					var to := c * 1.25 + Vector3(randf_range(-0.05, 0.07) * s, 0.0, randf_range(-0.07, 0.07)) * k
					to.x = s * maxf(s * to.x, -0.085)
					_df_to[i] = to
				_df_u[i] = minf((ph - ds) / (1.0 - ds), 0.999)
				_df[i] = (_df_from[i] as Vector3).lerp(_df_to[i], smoothstep(0.0, 1.0, _df_u[i]))
		elif (_df_u[i] as float) < 1.0:
			_df_u[i] = minf((_df_u[i] as float) + dt / 0.30, 1.0)
			var u: float = _df_u[i]
			_df[i] = (_df_from[i] as Vector3).lerp(_df_to[i], smoothstep(0.0, 1.0, u)) + Vector3(0, 0.055 * sin(PI * u), 0)
	if not walking and not stepping:
		var err := c * 1.2 - ((_df[0] as Vector3) + (_df[1] as Vector3)) * 0.5
		err.y = 0.0
		if err.length() > lerpf(0.025, 0.085, k):   # about to fall over: the foot on that side catches it
			var i := 0 if err.x > 0.0 else 1
			if absf(err.z) > 1.4 * absf(err.x):     # forward / back: the one left behind
				i = 0 if ((_df[0] as Vector3).z - (_df[1] as Vector3).z) * err.z < 0.0 else 1
			var s := 1.0 - 2.0 * i
			var o2: Vector3 = _df[1 - i]
			var to := c * 1.2 + err * 0.9 + Vector3(s * 0.03, 0.0, randf_range(-0.03, 0.03)) * k
			to.x = s * clampf(s * to.x, maxf(s * o2.x - 0.07, -0.2), s * o2.x + 0.26)
			to.y = 0.0
			_df_from[i] = _df[i]
			_df_to[i] = to
			_df_u[i] = 0.0
	for i in 2:
		foot[i] = (foot[i] as Vector3) + (_df[i] as Vector3) * minf(k * 10.0, 1.0)
	o["px"] += c.x
	o["pz"] += c.z
	o["py"] += k * 0.16 * late.x
	o["pr"] += k * 0.07 * late.x
	o["hip"] -= k * (0.022 + 0.05 * pow(maxf(0.0, sin(a * 0.61 + 2.0 * f)), 10.0)) + 0.10 * c.length_squared() / 0.1   # a knee gives now and then
	o["sz"] -= k * (0.26 * late.x - 0.05 * sin(a * 1.9))
	o["sp"] += k * (0.10 + 0.20 * late.z)
	o["sy"] += k * 0.14 * late2.x
	var n := fmod(_t + float(_style % 7), 6.5)   # nods off, comes to with a jerk
	var nod := smoothstep(3.6, 5.3, n) * (1.0 - smoothstep(5.35, 5.6, n))
	o["np"] += k * (0.16 + 0.40 * nod - 0.10 * late2.z)
	o["nz"] -= k * 0.34 * late2.x
	o["ny"] += k * 0.28 * sin(a * 0.57 + 2.0)
	# arms: loose, and out to the side he is falling to
	var loose := smoothstep(0.2, 0.9, k) * (1.0 - dance)
	for i in 2:
		var s := 1.0 - 2.0 * i
		var fall := clampf(0.55 * absf(late.x) + 0.45 * maxf(0.0, -s * late.x) + 0.3 * absf(late.z), 0.0, 1.0)
		var p := Vector3(s * (0.40 + 0.12 * fall) + c.x, 0.92 + 0.34 * fall, 0.12 + 0.12 * late2.z - 0.04 * s * late2.x)
		_layer(tgt, wt, i, p, loose * (0.18 + 0.62 * fall), 0.35)

func _lean_speed(dt: float) -> float:   # how fast the owner moves the body (model units); sets the direction
	var d := global_position - _lean_last
	_lean_last = global_position
	d.y = 0.0
	if dt > 0.0 and d.length() < 0.5:   # else: put somewhere else
		_lean_v = lerpf(_lean_v, minf(d.length() / dt, 2.5), 1.0 - exp(-dt * 7.0))
		if d.length() > 0.004:
			_lean_dir = -1.0 if d.normalized().dot(global_basis.z) < -0.35 else 1.0
	return _lean_v / model.scale.x if _lean_v > 0.06 else 0.0

# Limp on somebody's shoulder. b = [hip height, pelvis z, spine pitch, neck pitch] so far; returns the new ones.
func _ov_lean(b: Array, o: Dictionary, foot: Array, tgt: Array, wt: Array, pitch: Array, toe: Array) -> Array:
	var w := smoothstep(0.0, 1.0, _lw)
	var go := clampf(_v / 0.6, 0.0, 1.0)
	var weak := maxf(0.0, cos(TAU * (_phase - 0.5)))         # on the bad leg: he drops into the shoulder
	var step := cos(2.0 * TAU * _phase)
	var slow := sin(_t * 1.1 + float(_style))
	var st := stumbling()
	var n := fmod(_t + float(_style % 5), 8.0)                # the head drops back, rolls over and comes down again
	var back := smoothstep(4.6, 5.0, n) * (1.0 - smoothstep(5.9, 6.15, n)) * (1.0 - st)
	var to := {"hip": 0.0, "pz": 0.0, "sp": 0.0, "sy": -0.16, "sz": -0.14 - 0.07 * go * weak - 0.02 * slow - 0.06 * st, "np": 0.0,
		"ny": 0.30 + 0.12 * slow - 0.5 * back, "nz": -0.27 - 0.08 * go * step - 0.06 * slow + 0.12 * back,
		"px": 0.02 + 0.02 * slow + 0.03 * go * weak - 0.05 * st, "pr": -0.05 - 0.07 * go * weak, "py": 0.10 * go * cos(TAU * _phase)}
	var nod := 0.52
	var bow := 0.30
	if _led != null and not _led.is_in_group("characters"):   # the player sees the face, not the crown
		to["ny"] = 1.12 + 0.12 * slow - 0.5 * back
		to["sy"] = 0.22
		to["nz"] -= 0.12
		nod = 0.20
		bow = 0.17
	for k: String in to:
		o[k] = lerpf(o[k], to[k], w)
	# the near leg throws itself forward and gives when he stands on it, the far one is pulled along on its toe
	var a0: Vector3 = _rest["l"]["A"]
	var a1: Vector3 = _rest["r"]["A"]
	var f0: Vector3 = _feet[0]
	var f1: Vector3 = _feet[1]
	var near := Vector3(a0.x - 0.01, a0.y + maxf(f0.y - a0.y, 0.0) * 1.5, f0.z * 0.95 + 0.03 + 0.10 * st)
	var drag := Vector3(a1.x - 0.02 * go, a1.y + 0.055 * go, f1.z * 0.55 - 0.03 - 0.22 * go - 0.06 * st)
	_feet[0] = f0.lerp(near, w)
	_feet[1] = f1.lerp(drag, w)
	for i in 2:
		foot[i] = (foot[i] as Vector3) * (1.0 - w)
	pitch[1] = lerpf(pitch[1], 0.80 * go, w)
	toe[0] = lerpf(toe[0], 0.28, w)
	toe[1] = lerpf(toe[1], 0.40, w)
	if held == null:   # the other arm dangles
		_layer(tgt, wt, 1, Vector3(-0.27 - 0.10 * st, 0.80 - 0.02 * go * weak + 0.10 * st, 0.22 + 0.09 * go * sin(TAU * _phase - 0.6) + 0.02 * slow), w, 0.1)
	return [lerpf(b[0], 0.862 - go * (0.02 + 0.045 * weak) - 0.09 * st, w), lerpf(b[1], 0.0, w),
		lerpf(b[2], bow + 0.06 * go * weak + 0.02 * slow + 0.16 * st - 0.08 * back, w), lerpf(b[3], nod + 0.08 * go * step + 0.06 * slow - 0.95 * back + 0.2 * st, w)]

# The left arm of the one who is led: the wrist is where the helper has it.
func _ov_led(dt: float, tgt: Array, wt: Array) -> void:
	_stum = minf(_stum + dt / 0.8, 1.0)
	if _led != null and not is_instance_valid(_led):
		_led = null
	_lk = move_toward(_lk, 1.0 if _led != null else 0.0, dt * (2.6 if _led != null else 1.6))
	if _led != null:
		var to: Vector3 = model.global_transform.affine_inverse() * (grip_point() + grip_axis() * 0.085)
		_led_at = to
	_layer(tgt, wt, 0, _led_at, smoothstep(0.0, 1.0, _lk), 0.3)
	_pole[0] = Vector3(0.1, 0.45, -1.0) if _led == null or _led.is_in_group("characters") else Vector3(0.1, 0.0, -1.0)   # behind their neck
	_pole_w[0] = smoothstep(0.45, 1.0, arm_over) * _lk

# On the player's shoulder: whatever the build, the head hangs at the right edge of their view, never in front of their eyes.
func _head_1p(dt: float) -> void:
	if not is_instance_valid(_led) or _led.is_in_group("characters"):
		return
	var pelvis: Node3D = joints["pelvis"]
	var skull := model.global_transform * (pelvis.transform * (joints["spine"] as Node3D).transform * (joints["neck"] as Node3D).transform * Vector3(0, 0.185, -0.012))
	var f := _ahead(_led)
	var eye := _led.global_position + Vector3(0, 1.58, 0)
	var side := clampf((global_position - eye).dot(f.cross(Vector3.UP)) - 0.10, 0.28, 0.38)
	var d := eye + f.cross(Vector3.UP) * side + f * 0.35 - Vector3(0, 0.06, 0) - skull
	d.y = clampf(d.y, -0.14, 0.08)
	_nudge = d if _nudge == Vector3.INF else _nudge.lerp(d, 1.0 - exp(-2.5 * dt))   # slowly: the lolling stays
	var out := skull + _nudge - eye
	if out.length() < 0.34:
		_nudge += out.normalized() * (0.34 - out.length())
	var aside := 0.80 * out.dot(f) - out.dot(f.cross(Vector3.UP))   # the middle of the picture stays free
	if aside > 0.0:
		_nudge += f.cross(Vector3.UP) * aside
	pelvis.position += model.global_basis.inverse() * _nudge * smoothstep(0.5, 1.0, arm_over) * smoothstep(0.0, 1.0, _lw)

# On the player's shoulder: seen from their eyes the arm has to come from behind their neck, over the left shoulder and down in
# front. No arm is that long, but the elbow is behind the camera: the forearm is simply put where it belongs.
func _arm_1p() -> void:
	var sh: Node3D = joints["shoulder_l"]
	var el: Node3D = joints["elbow_l"]
	var r: Dictionary = _rest["l"]
	var arm: Vector3 = (r["E"] as Vector3) - (r["S"] as Vector3)
	_far_arm = 0.0
	el.position = arm
	if _led == null or not is_instance_valid(_led) or _led.is_in_group("characters"):
		return
	_far_arm = smoothstep(0.55, 0.85, arm_over) * _lk
	var f := _ahead(_led)
	var neck := _led.global_position + Vector3(0, 1.42, 0) - f * 0.20
	var to: Vector3 = (((sh.get_parent() as Node3D).global_transform.affine_inverse() * neck) - sh.position).normalized()
	sh.quaternion = sh.quaternion.slerp(Quaternion(Vector3.BACK, to) * Quaternion(arm.normalized(), Vector3.BACK), _far_arm)
	var inv := model.global_transform.affine_inverse()
	var v: Vector3 = (r["P"] as Vector3) - (r["E"] as Vector3)
	var z := (inv.basis * grip_axis()).normalized()
	var b := Basis(Quaternion(z, 1.3) * Quaternion(Vector3.BACK, z) * Quaternion(v.normalized(), Vector3.BACK))   # the palm hangs down
	var put := Transform3D(b, inv * grip_point() - b * (v * 0.74))
	var now := inv * el.global_transform
	el.global_transform = model.global_transform * now.interpolate_with(put, _far_arm)

# The helper: down on the haunches to take the wrist, hauling with both hands, then bent under the weight, one hand on the
# wrist on the shoulder, the other arm round the back. b as in _ov_lean.
func _ov_help(dt: float, b: Array, o: Dictionary, foot: Array, tgt: Array, wt: Array) -> Array:
	_hw = move_toward(_hw, 1.0 if _help != null else 0.0, dt * 2.6)
	var w := smoothstep(0.0, 1.0, _hw)
	if _help != null:
		var g: Node3D = _help
		var ov: float = g.get("arm_over")
		var inv := model.global_transform.affine_inverse()
		var wr: Transform3D = g.call("wrist")
		var grip: Vector3 = g.call("grip_point")
		var l := wr.origin.lerp(grip, smoothstep(0.6, 1.0, ov))
		var r_front := wr.origin - wr.basis.z * 0.13
		var h: float = (g.get("model") as Node3D).scale.y
		var r_back := g.global_transform * (Vector3(-0.15, 1.06, -0.135) * h)
		var u := smoothstep(0.35, 0.95, ov)
		_help_at = [inv * l + Vector3(0.02, 0.005, 0.02) * ov, inv * r_front.lerp(r_back, u), g.call("low"), ov, g.call("stumbling")]
	var down: float = _help_at[2]
	var ov: float = _help_at[3]
	var st: float = _help_at[4]
	var go := clampf(_v / 0.6, 0.0, 1.0)
	var weak := maxf(0.0, cos(TAU * _phase))                  # his bad leg (half a cycle behind): the weight comes over
	var duck := sin(PI * clampf(ov * 1.15 - 0.1, 0.0, 1.0))
	var haul := (1.0 - ov) * (1.0 - down) * down * 4.0
	for i in 2:
		_layer(tgt, wt, i, _help_at[i], w, 0.3)
	_pole[0] = Vector3(0.7, -1.0, 0.1)
	_pole[1] = Vector3(-0.6, -1.0, -0.2).lerp(Vector3(-0.1, -0.35, -1.0), ov)
	_pole_w = [w, w]
	var to := {"sz": -0.05 + 0.06 * go * weak + 0.10 * st, "sy": 0.10 * ov, "px": ov * (0.02 - 0.03 * go * weak) - 0.05 * st, "pr": 0.03 * ov * go * weak,
		"nz": -0.13 * ov, "ny": -0.12 * ov * (1.0 + sin(_t * 0.7)), "np": 0.0}
	for k: String in to:
		o[k] = lerpf(o[k], to[k], w)
	foot[0] = (foot[0] as Vector3).lerp(Vector3(0.05, 0, 0.17) * (1.0 - ov), w)   # one foot forward while pulling
	foot[1] = (foot[1] as Vector3).lerp(Vector3(-0.05, 0, -0.15) * (1.0 - ov), w)
	return [lerpf(b[0], (b[0] as float) - 0.03 - 0.33 * down * (1.0 - ov) - 0.10 * duck - 0.02 * go * weak - 0.05 * st, w),
		lerpf(b[1], -0.12 * down * (1.0 - ov) - 0.10 * haul, w),
		lerpf(b[2], 0.13 + 0.62 * down * (1.0 - ov) - 0.10 * haul + 0.28 * duck + 0.10 * st, w),
		lerpf(b[3], -0.06 - 0.30 * down * (1.0 - ov) + 0.15 * duck, w)]

# On the stairs both feet stand on the treads; returns what the hips have to go up or down for it (model units).
func _on_steps(dt: float) -> float:
	if not floor_at.is_valid():
		return 0.0
	for i in 2:
		var at := model.global_transform * ((_feet[i] as Vector3) + Vector3(0, 0, 0.04))
		var y: float = floor_at.call(at)
		var want := 0.0 if is_nan(y) else clampf(y - global_position.y, -0.35, 0.35) / model.scale.y
		_step[i] = move_toward(_step[i], want, dt * (4.0 if want > float(_step[i]) else 2.2))
		_feet[i] = (_feet[i] as Vector3) + Vector3(0, _step[i], 0)
	var lo := minf(_step[0], _step[1])
	return clampf(lo + 0.05 if lo < -0.05 else maxf(lo, 0.0), -0.22, 0.12)

# ---------------------------------------------------------------- round 32: paramedics and stretcher
# hold_at(): both hands at two world points (handles of a stretcher, a person's shoulders), every frame while it lasts; the
# body goes down as far as the hands are low, on one knee with kneel. The owner moves the body, anim_speed walks the legs.
# let_go() ends it. lie_flat(k): from whatever pose they lie in to flat on the back, hands on the belly; k 0..1, every
# frame while it changes; the body origin is then the middle of the lying body, head towards -z.

const HANDS_UP := 0.80       # hands at this height: standing straight
var _flat_from := []

func hold_at(a: Vector3, b: Vector3, kneel := 0.0) -> void:
	if pose.is_empty():
		_crossfade(0.3)
	var inv := model.global_transform.affine_inverse()
	var l := inv * a
	var r := inv * b
	if l.x < r.x:
		var x := l
		l = r
		r = x
	var low := clampf((HANDS_UP - minf(l.y, r.y)) / 0.66, 0.0, 1.0)
	var go := clampf(_v / WALK_SPEED, 0.0, 1.0)
	var ahead := clampf((l.z + r.z) * 0.5, 0.0, 0.7)
	var hip := lerpf(0.905 - 0.02 * go + 0.016 * go * cos(2.0 * (TAU * _phase - PI * 0.58)), 0.46, low)
	var sp := lerpf(0.06 + 0.25 * ahead, 0.72 + 0.35 * ahead, low)
	hip = lerpf(hip, 0.52, kneel)
	sp = lerpf(sp, 0.30 + 0.9 * ahead * low, kneel)
	pose = {"hip": hip, "pz": lerpf(-0.02, -0.17, low) * (1.0 - kneel), "sp": sp, "np": -0.45 * sp + 0.25 * low, "ny": 0.0, "nz": 0.0, "l": l, "r": r,
		"fl": Vector3(0.02, 0, 0.16 * low + 0.10 * kneel), "fr": Vector3(-0.02, 0.04 * kneel, -0.12 * low - 0.36 * kneel)}
	if kneel > 0.0:
		pose["fp"] = [0.0, 1.05 * kneel]

func let_go() -> void:
	if not pose.is_empty():
		_crossfade(0.35)
		pose = {}

func lie_flat(k: float) -> void:
	var j := joints
	var all: Array = ["pelvis", "spine", "neck"] + SHOULDERS + ELBOWS + HIPS + KNEES + ANKLES
	if _flat_from.is_empty():
		for n: String in all:
			_flat_from.append((j[n] as Node3D).transform)
		_end_fx()
		set_process(false)
	for i in all.size():
		(j[all[i]] as Node3D).transform = _flat_from[i]
	var pelvis: Node3D = j["pelvis"]
	pelvis.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.125, -0.06))
	(j["spine"] as Node3D).basis = Basis.IDENTITY
	(j["neck"] as Node3D).basis = Basis(Vector3.RIGHT, 0.16)
	var inv := (pelvis.transform * (j["spine"] as Node3D).transform).affine_inverse()
	for i in 2:
		var s := 1.0 - 2.0 * i
		var r: Dictionary = _rest[SIDES[i]]
		(j[HIPS[i]] as Node3D).basis = Basis(Vector3.BACK, s * 0.03)
		(j[KNEES[i]] as Node3D).basis = Basis(Vector3.RIGHT, 0.04)
		(j[ANKLES[i]] as Node3D).basis = Basis.from_euler(Vector3(0.45, s * 0.25, 0.0))
		var hand := Vector3(s * 0.07, _belly_y() + 0.02 * i, -0.13 + 0.05 * i)
		_ik(j[SHOULDERS[i]], j[ELBOWS[i]], r["S"], r["E"], r["P"], inv * hand, -1.0, s * 0.35)
	for i in all.size():
		var n: Node3D = j[all[i]]
		var from: Transform3D = _flat_from[i]
		n.transform = Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(n.basis.get_rotation_quaternion(), k)), from.origin.lerp(n.position, k))

# ---------------------------------------------------------------- co-op
# Moves only several players need, and the mirror. Lasting poses (drag_pose, texting, dance_ready) are overlays in _ov_co and go on
# while walking; the rest are keyed moves (_keys_co). black_out() is a lie_down() with a fall of its own, so whatever knows
# "lie_down" (dragging, getting up) works on them too. Scenes of several people: duo.gd.

signal gave                             # give_to(): the hands meet now (whoever owns the thing moves it over)
signal acted(action: String, data: Array)   # an action really starts, "" = it was cut off: net_act() on the copies

const KEYS_CO := ["give", "take", "pour", "step_up", "step_down", "step_left", "step_right", "step_miss", "step_end"]
const KEYS_BOX := ["jab", "hook", "uppercut", "dodge", "box_hit", "knockdown", "get_up", "victory"]
const KEYS_1ST := ["pickup", "cheers", "grab", "drink", "throw", "drink_cup", "light_up", "smoke_puff", "punch", "hit", "putdown"]
const STROLL := ["drink", "smoke_puff", "light_up", "cheers", "shot", "laugh", "shrug", "give", "take", "hand_over"]   # legs free (puppets)
const HANDLING := ["pickup", "putdown", "grab", "light_up", "give", "take", "lie_down"]   # the hands are not yet as net_state says
const GIVE_T := 0.6
const LAND_T := 0.25                    # dance_step(): from the call to the beat
const READY_R := Vector3(-0.25, 1.10, 0.25)
const READY_FOOT := 0.05

var puppet := false:                    # a copy of a Character that lives on another computer
	set(v):
		puppet = v
		if v:
			collision_layer = 0
			collision_mask = 0
var staged := false                     # a scene (duo.gd) moves the body: no physics, nothing sent, nothing taken from the net
var _echo := false                      # the present action came from net_act(): no signals, nothing in the world changes
var _net_in := false
var _net_pos := Vector3.INF
var _net_yaw := 0.0
var _net_vel := Vector3.ZERO
var _net_age := 0.0
var _net_gap := 0.05                    # seconds between two updates, smoothed
var _net: Array = []                    # the last net_state()
var _net_due := false                   # ... whose things in the hands are still to come
var _net_load: Array = []
var _net_kind: Array = []               # pickup
var _way := Vector2(0, 1)               # own axes: where the body goes, (0, 1) = ahead
var _way_v := Vector3.ZERO
var _way_at := Vector3.INF
var _co_on := false                     # one of the overlays shows
var _drag_on := false
var _drw := 0.0
var _drag_l := Vector3.INF
var _drag_r := Vector3.INF
var _text_on := false
var _txw := 0.0
var _phone: Node3D
var _ready_on := false
var _rdw := 0.0
var _beat_at := 0.0                     # a beat of the dance, on _t
var _ko := false
var _give_at := Vector3.INF             # where the hands meet / the arm that pull_in grabs (world)
var _tap_at := Vector3.INF
var _pour_secs := 1.5
var _good := true
var _side_to := 1.0                     # dance_finish: the partner is on that side (+x = own left)

# ---------------- poses that last

# Bent over, both hands on somebody's wrists (drag_hands, every frame, world), hauling. The owner moves and turns the body; it
# faces the one on the floor and goes backwards. Best 0.55 m from the wrists.
func drag_pose(on: bool) -> void:
	if on and not _drag_on:
		_way_at = Vector3.INF
	_drag_on = on
	_co_on = _co_on or on

func drag_hands(l: Vector3, r: Vector3) -> void:
	_drag_l = l
	_drag_r = r

func texting(on: bool) -> void:   # the phone up in the left hand, walking allowed
	_text_on = on
	_co_on = _co_on or on

# Bouncing on the spot between the steps; call it on a beat.
func dance_ready(on: bool) -> void:
	if on and not _ready_on:
		_beat_at = _t
	_ready_on = on
	_co_on = _co_on or on

# ---------------- one-shots

func black_out() -> void:   # hand to the head, eyes roll, over backwards (2.1 s); stays down
	if _down or template.has("kid") or _action == "lie_down":
		return
	_end_lean()
	drop_cigarette()
	texting(false)
	drag_pose(false)
	dance_ready(false)
	let_go()
	box_stance(false)
	_drop_load()
	_flop = 1.0 if _style % 2 == 0 else -1.0
	_ko = true
	_force("lie_down")
	_turn_to = _free_yaw() if not puppet else INF

func wake_up() -> void:
	get_on_feet()

# Holds the right hand out to `target`, who reaches for it too (a Character with an empty right hand).
func give_to(target: Node3D) -> void:
	if busy() or _down or target == null:
		return
	face(target.global_position)
	var to := target.global_position - global_position
	to.y = 0.0
	var d := to.normalized() * clampf(to.length(), 0.5, 1.5)
	_give_at = global_position + d * 0.5 + Vector3(0, 1.06 * model.scale.y, 0)   # its base stands there; one hand low, the other high on it
	_force("give")
	if target.has_method("_reach_for") and not target.call("busy") and target.get("held") == null:
		target.call("_reach_for", self, _give_at)

func _reach_for(giver: Node3D, p: Vector3) -> void:
	if _down or staged:
		return
	face(giver.global_position)
	_give_at = p
	_take_kind = _kind_of(giver.get("held"))
	_force("take")

# At a keg (the nearest one in reach, stand about 0.45 m from its tap and face it): the left hand opens the tap, the right one holds a
# glass under it. With empty hands a glass appears and stays in the hand as `held`.
func pour(secs: float) -> void:
	if busy() or _down:
		return
	_pour_secs = maxf(secs, 0.3)
	_tap_at = model.global_transform * Vector3(0.0, 1.17 / model.scale.y, 0.50)
	var best := 1.2
	for k: Node3D in get_tree().get_nodes_in_group("keg"):
		var tap := k.global_transform * Vector3(0.0, 0.10, 0.11)
		var d := Vector2(tap.x - global_position.x, tap.z - global_position.z).length()
		if d < best and absf(tap.y - global_position.y - 1.1) < 0.6:
			best = d
			_tap_at = tap
	if best < 1.2:
		face(_tap_at)
	_force("pour")

# One move that lands on the beat LAND_T after the call. Directions as somebody in front of the dancer sees them ("left" goes to the
# viewer's left, the dancer's own right). May follow each other every beat. good = false: half-hearted and shaky.
func dance_step(dir: String, good := true) -> void:
	if _down or not ("step_" + dir) in KEYS_CO or dir in ["miss", "end"]:
		return
	_good = good
	_force("step_" + dir)

func dance_miss() -> void:   # trips over the own feet, 0.95 s
	if not _down:
		_force("step_miss")

# Final pose, held 1.6 s: together with the nearest other dancer within 2.5 m, the inner hands up together, the outer ones out.
func dance_finish() -> void:
	if _down:
		return
	_give_at = Vector3.INF
	_side_to = 1.0
	var best := 2.5
	for c: Node3D in get_tree().get_nodes_in_group("characters"):
		if c == self or not (c.get("_ready_on") == true or str(c.get("_action")).begins_with("step_")):
			continue
		var d := c.global_position.distance_to(global_position)
		if d < best:
			best = d
			_side_to = 1.0 if to_local(c.global_position).x > 0.0 else -1.0
			_give_at = (c.global_position + global_position) * 0.5 + Vector3(0, 1.62, 0)
	_force("step_end")

# ---------------- keys

func _keys_ko(rest: Vector3, lrest: Vector3) -> Array:
	return [_fk(0.0, 0.925, 0.0, 0.0, 0.0, rest, lrest),
		_fk(0.28, 0.915, 0.0, 0.10, 0.22, Vector3(-0.07, 1.66, 0.13), Vector3(0.36, 0.95, 0.12), {"px": 0.04, "sz": -0.08, "nz": -0.18, "el": 0.7}),
		_fk(0.56, 0.90, 0.02, -0.04, -0.45, Vector3(-0.16, 1.52, 0.18), Vector3(0.34, 0.86, 0.06), {"px": -0.05, "sz": 0.14, "nz": 0.28, "ny": 0.2, "el": 0.6}),
		_fk(0.80, 0.87, 0.0, -0.10, -0.55, Vector3(-0.34, 0.90, 0.04), Vector3(0.33, 0.88, 0.04), {"px": 0.02, "sz": -0.04, "nz": -0.2, "pp": -0.12, "fp": -0.15}),
		_fk(1.08, 0.70, -0.14, -0.10, -0.35, Vector3(-0.42, 1.12, 0.18), Vector3(0.44, 1.08, 0.16), {"pp": -0.62, "fl": Vector3(0.06, 0.05, 0.34), "fr": Vector3(-0.06, 0.02, 0.24), "fp": -0.5}),
		_fk(1.32, 0.13, -0.16, 0.0, -0.05, Vector3(-0.60, 0.09, -0.42), Vector3(0.58, 0.10, -0.66), {"pp": -1.50, "fl": Vector3(0.12, 0.26, 0.60), "fr": Vector3(-0.09, 0.18, 0.52), "fp": -1.0}),
		_fk(1.46, 0.20, -0.16, 0.06, 0.18, Vector3(-0.58, 0.18, -0.42), Vector3(0.56, 0.18, -0.74), {"pp": -1.50, "fl": Vector3(0.12, 0.10, 0.66), "fr": Vector3(-0.09, 0.12, 0.44), "fp": -1.1}),
		_fk(1.62, 0.125, -0.15, 0.0, -0.04, Vector3(-0.50, 0.07, -0.36), Vector3(0.56, 0.07, -0.86), {"pp": -1.55, "nz": 0.05, "fl": Vector3(0.12, 0.035, 0.68), "fr": Vector3(-0.07, 0.0, 0.34), "fp": -1.25})]

func _keys_co(a: String) -> Array:
	var rest: Vector3 = HOLD if held != null else _rest["r"]["P"]
	var lrest: Vector3 = _rest["l"]["P"]
	match a:
		"give", "take":
			var p := _over(model.global_transform.affine_inverse() * _give_at if _give_at != Vector3.INF else Vector3(-0.03, 1.07, 0.5))
			var far := clampf(p.z - 0.46, 0.0, 0.4)   # further than an arm: leans over and puts a foot forward
			var e := {"l": lrest, "sy": 0.22, "fl": Vector3(0, 0, 0.5 * far), "el": 0.35}
			var back := 0.10 if a == "take" else 0.05
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}),
				_k(GIVE_T - 0.14, 0.92 - 0.1 * far, 0.02 + 0.4 * far, 0.05 + 0.8 * far, 0.06, p + Vector3(-0.02, 0.0, -back), e),
				_k(GIVE_T, 0.92 - 0.1 * far, 0.03 + 0.45 * far, 0.06 + 0.9 * far, 0.10, p, e),
				_k(GIVE_T + 0.16, 0.92 - 0.1 * far, 0.03 + 0.45 * far, 0.06 + 0.9 * far, 0.04, p, e),
				_k(1.25, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest})]
		"pour":
			var inv := model.global_transform.affine_inverse()
			var tap := inv * _tap_at
			var lean := clampf((tap.z - 0.42) * 0.9, 0.05, 0.4)
			var out := func(t: float, tilt: float, l: Vector3, nod: float) -> Array:   # the rim under the spout, the glass tipped toward it
				var rim := tap + Vector3(0.0, -0.05, -0.035)
				var r := rim - Vector3(0.0, cos(tilt), sin(tilt)) * (0.16 - (_gh if _gkind != "" else 0.07)) / model.scale.y - _grip_off()
				return _k(t, 0.915, 0.0, lean, 0.30 + nod, r, {"l": l, "lw": 1.0, "tilt": tilt, "ny": 0.10, "nz": 0.05, "el": 0.45, "ll": 0.6})
			var on := tap + Vector3(0.015, 0.015, -0.01)
			var s := _pour_secs
			return [_k(0.0, 0.925, 0.0, 0.0, 0.0, rest, {"l": lrest}),
				out.call(0.35, 0.95, on + Vector3(0.02, 0.05, -0.05), 0.0),
				out.call(0.50, 0.95, on, 0.03),
				out.call(0.50 + s, 0.55, on + Vector3(0.0, -0.012, -0.012), 0.10),
				out.call(0.62 + s, 0.45, on + Vector3(0.0, 0.03, -0.03), 0.05),
				_k(1.15 + s, 0.925, 0.0, 0.0, 0.0, HOLD, {"l": lrest})]
	return _keys_step(a, lrest)

func _keys_step(a: String, lrest: Vector3) -> Array:
	var m := Vector3(-1, 1, 1)
	var home := func(t: float) -> Array:   # where dance_ready takes over again
		if not _ready_on:
			return _fk(t, 0.925, 0.0, 0.0, 0.0, _rest["r"]["P"], lrest)
		return _fk(t, 0.885, 0.0, 0.05, 0.0, READY_R, READY_R * m, {"fl": Vector3(READY_FOOT, 0, 0), "fr": Vector3(-READY_FOOT, 0, 0), "el": 0.45, "ll": 0.45})
	var start: Array = home.call(0.0)
	start[6] = (start[6] as Dictionary).duplicate()
	start[6].erase("fl")   # (the feet set out from where they are)
	start[6].erase("fr")
	if a == "step_miss":   # one foot catches the other, he lurches after it, windmills, stands there and holds his head
		return [start,
			_fk(0.14, 0.87, 0.05, 0.38, -0.15, Vector3(-0.50, 1.50, 0.14), Vector3(0.42, 1.05, 0.42), {"px": 0.08, "sz": -0.24, "sy": 0.25, "fr": Vector3(0.17, 0.05, 0.24)}),
			_fk(0.32, 0.77, 0.12, 0.62, -0.45, Vector3(-0.60, 1.16, -0.06), Vector3(0.56, 1.58, 0.12), {"px": 0.17, "sz": -0.30, "sy": -0.25, "nz": 0.2, "fr": Vector3(0.24, 0.0, 0.32), "fl": Vector3(0.04, 0.10, -0.16)}),
			_fk(0.50, 0.80, 0.08, 0.05, -0.30, Vector3(-0.44, 1.62, 0.20), Vector3(0.62, 1.12, 0.04), {"px": 0.16, "sz": 0.16, "sy": 0.12, "nz": -0.2, "fr": Vector3(0.10, 0.0, 0.10), "fl": Vector3(0.22, 0.0, 0.16)}),
			_fk(0.70, 0.89, 0.02, 0.10, 0.28, Vector3(-0.12, 1.70, 0.08), Vector3(0.30, 0.95, 0.12), {"px": 0.04, "nz": 0.16, "ny": -0.25, "el": 0.95, "fr": Vector3(-0.02, 0, 0.02), "fl": Vector3(0.08, 0, 0.04)}),
			home.call(0.95)]
	if a == "step_end":   # written for a partner on the own left (+x)
		var s := _side_to
		var up := Vector3(0.42, 1.72, 0.12)
		if _give_at != Vector3.INF:
			up = model.global_transform.affine_inverse() * _give_at
			up.x = absf(up.x)
		var sh := Vector3(0.24, 1.44, 0.0)
		up = sh + (up - sh).limit_length(0.57)
		var pose_ := func(t: float, out: Vector3, hip: float) -> Array:
			return _fk(t, hip, 0.0, -0.05, -0.12, out, up, {"px": 0.05, "sz": 0.16, "pr": 0.08, "ny": -0.10, "nz": 0.08, "el": 0.3, "ll": 0.2,
				"fr": Vector3(-0.40, 0.0, 0.14), "fl": Vector3(0.02, 0, 0)})
		var keys := [start,
			_fk(0.12, 0.82, 0.0, 0.16, 0.05, Vector3(-0.10, 1.20, 0.34), Vector3(0.16, 1.20, 0.34), {"fr": Vector3(-0.16, 0.08, 0.08)}),
			pose_.call(LAND_T, Vector3(-0.60, 1.86, 0.10), 0.80),
			pose_.call(0.45, Vector3(-0.62, 1.80, 0.10), 0.83),
			pose_.call(1.0, Vector3(-0.61, 1.83, 0.12), 0.82),
			pose_.call(1.85, Vector3(-0.61, 1.82, 0.10), 0.83),
			home.call(2.25)]
		(keys[-1][6] as Dictionary).merge({"l": lrest}, false)
		return _mirror(keys) if s < 0.0 else keys
	var pre: Array
	var land: Array
	match a:
		"step_up":   # jumps to a big star, on the toes
			pre = _fk(0.11, 0.79, -0.03, 0.28, 0.0, Vector3(-0.32, 0.86, 0.04), Vector3(0.32, 0.86, 0.04))
			land = _fk(LAND_T, 0.965, 0.0, -0.10, -0.24, Vector3(-0.42, 1.92, 0.06), Vector3(0.42, 1.92, 0.06),
				{"fl": Vector3(0.17, 0.045, 0.0), "fr": Vector3(-0.17, 0.045, 0.0), "fp": 0.42, "el": 0.15, "ll": 0.15, "shr": 0.03})
		"step_down":   # right down, knees out, both hands on the floor, the face up
			pre = _fk(0.10, 0.93, 0.0, -0.05, -0.1, Vector3(-0.30, 1.40, 0.28), Vector3(0.30, 1.40, 0.28))
			land = _fk(LAND_T, 0.40, -0.10, 1.05, -0.85, Vector3(-0.17, 0.14, 0.38), Vector3(0.17, 0.14, 0.38),
				{"fl": Vector3(0.17, 0, 0.02), "fr": Vector3(-0.17, 0, 0.02), "el": 0.5, "ll": 0.5})
		"step_left":   # disco: the arm points up and out, a hand on the other hip, that leg stretched
			pre = _fk(0.11, 0.86, 0.0, 0.10, 0.1, Vector3(0.14, 1.02, 0.28), Vector3(0.30, 1.05, 0.16), {"px": 0.05, "sy": 0.35})
			land = _fk(LAND_T, 0.83, 0.0, -0.02, -0.14, Vector3(-0.60, 1.84, 0.10), Vector3(0.24, 1.03, 0.04),
				{"px": -0.11, "sz": 0.12, "pr": -0.10, "ny": -0.55, "nz": 0.05, "sy": -0.12, "fl": Vector3(0.32, 0, 0.02), "fr": Vector3(-0.08, 0, 0.04), "el": 0.1, "ll": 1.35})
		_:   # "step_right": a big side kick, both arms thrown out the same way, the body leans off
			pre = _fk(0.11, 0.84, 0.0, 0.12, 0.05, Vector3(-0.44, 1.25, 0.16), Vector3(-0.02, 1.22, 0.32), {"px": -0.06, "sy": -0.3, "fl": Vector3(0.05, 0.16, 0.10)})
			land = _fk(LAND_T, 0.90, 0.0, 0.0, -0.05, Vector3(0.14, 1.36, 0.36), Vector3(0.66, 1.40, 0.12),
				{"px": -0.12, "sz": 0.24, "pr": 0.12, "ny": 0.50, "sy": 0.25, "fl": Vector3(0.62, 0.46, 0.06), "fr": Vector3(-0.03, 0, 0), "el": 0.6, "ll": 0.1})
	var back: Array = home.call(0.95)
	if not _good:   # half of it, then he wobbles
		for i in range(1, 5):
			land[i] = lerpf(back[i], land[i], 0.5)
		land[5] = (back[5] as Vector3).lerp(land[5], 0.55)
		var e: Dictionary = land[6]
		for n: String in e:
			if e[n] is Vector3:
				e[n] = (((back[6] as Dictionary).get(n, Vector3.ZERO)) as Vector3).lerp(e[n], 0.55)
			elif n != "lw":
				e[n] = float(e[n]) * 0.5
		var keys := [start, pre, land]
		for i in 2:
			var w: Array = land.duplicate()
			var we: Dictionary = e.duplicate()
			we["sz"] = float(e.get("sz", 0.0)) + (0.20 if i == 0 else -0.16)
			we["nz"] = 0.2 if i == 0 else -0.2
			w[0] = 0.42 + 0.16 * i
			w[4] = 0.30
			w[6] = we
			keys.append(w)
		return keys + [back]
	var held_: Array = land.duplicate()
	held_[0] = 0.40
	held_[1] = (land[1] as float) - (0.018 if a != "step_down" else -0.03)   # gives a little after the beat
	var late: Array = land.duplicate()
	late[0] = 0.62
	return [start, pre, land, held_, late, back]

# ---------------- events (called every frame of one of these actions, and of a mirrored one)

func _events_co() -> void:
	match _action:
		"give":
			if not _fx.has("gave") and _at >= GIVE_T:
				_fx["gave"] = true
				if not _echo:
					gave.emit()
		"pour":
			if _prop != null:
				_place(_prop)
				var full := clampf((_at - 0.5) / _pour_secs, 0.04, 1.0)
				var li: Node3D = _prop.get_child(0)
				li.scale.y = full
				li.position.y = 0.005 + 0.06 * full
				if _at >= 0.62 + _pour_secs and held == null:
					held = _prop
					_prop = null
					(held.get_node("straw") as Node3D).visible = true
					if not puppet:
						held.top_level = false
						held.reparent(get_parent())
		"pickup":
			if _echo and _at >= GRIP_T and held == null and not _net_kind.is_empty():
				held = _made(_net_kind)
				_hang(held)

func _make_pour() -> void:
	if held != null:
		return
	_prop = make_item("long_drink")
	_prop.top_level = true
	add_child(_prop)
	(_prop.get_node("straw") as Node3D).visible = false
	_place(_prop)

func _hang(item: Node3D) -> void:   # a copy keeps its things to itself, so they go when it goes
	if puppet:
		item.top_level = true
		add_child(item)
	else:
		get_parent().add_child(item)

func _leave(item: Node3D) -> void:   # put down for good
	if puppet:
		item.queue_free()
	else:
		item.add_to_group("empties")

func _let_fall(item: Node3D) -> void:
	item.global_basis = Basis(Vector3.UP, rotation.y)
	var tw := item.create_tween()
	tw.tween_property(item, "global_position:y", global_position.y, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_leave.bind(item))

func _drop_load() -> void:   # what was in both arms ends up on the floor in front
	if _carried == null or not is_instance_valid(_carried):
		_carried = null
		return
	var n := _carried
	_carried = null
	_net_load = []
	if held != null:
		held.visible = true
	if puppet:
		n.queue_free()
		return
	n.reparent(get_parent())
	n.global_transform = Transform3D(Basis(Vector3.UP, rotation.y), global_position + global_basis.z * 0.55)

# ---------------- the overlays

# b = [hip height, pelvis z, spine pitch, neck pitch] so far; returns the new ones and how much of the wandering gaze stays.
func _ov_co(dt: float, act: bool, b: Array, o: Dictionary, foot: Array, tgt: Array, wt: Array) -> Array:
	_drw = move_toward(_drw, 1.0 if _drag_on and not act else 0.0, dt * 3.5)
	_txw = move_toward(_txw, 1.0 if _text_on and not act else 0.0, dt * 3.5)
	_rdw = move_toward(_rdw, 1.0 if _ready_on else 0.0, dt * 4.0)
	_co_on = _drag_on or _text_on or _ready_on or _drw + _txw + _rdw > 0.0
	b = b.duplicate()
	b.append(1.0)
	if _rdw > 0.0 and not act:
		var w := smoothstep(0.0, 1.0, _rdw)
		var beat := (_t - _beat_at) * BPS
		var down := 0.5 + 0.5 * cos(TAU * beat)
		var sway := cos(PI * beat)   # from side to side, one beat each
		b[0] = lerpf(b[0], 0.905 - 0.04 * down, w)
		b[2] = lerpf(b[2], 0.05 + 0.03 * down, w)
		b[3] = lerpf(b[3], 0.06 * down - 0.04, w)
		b[4] = 1.0 - w
		o["px"] = lerpf(o["px"], 0.025 * sway, w)
		o["sz"] = lerpf(o["sz"], -0.05 * sway, w)
		o["sy"] = lerpf(o["sy"], 0.10 * sway, w)
		for i in 2:
			var s := 1.0 - 2.0 * i
			foot[i] = (foot[i] as Vector3).lerp(Vector3(s * READY_FOOT, 0, 0), w)
			_layer(tgt, wt, i, READY_R * Vector3(-s, 1, 1) + Vector3(0.025 * sway, 0.05 * (0.5 - down) + 0.03 * s * sway, 0.0), w, 0.45)
	if _drw > 0.0:
		b = _ov_drag(b, o, foot, tgt, wt)
	if _text_on or _txw > 0.0:
		var w := smoothstep(0.0, 1.0, _txw)
		if _phone == null:
			_make_phone()
		_phone.visible = _txw > 0.5
		if held_l != null and is_instance_valid(held_l):
			held_l.visible = not _phone.visible
		b[3] = lerpf(b[3], (b[3] as float) + 0.34, w)
		b[4] = (b[4] as float) * (1.0 - 0.85 * w)
		o["ny"] = lerpf(o["ny"], 0.12, w)
		var tap := 0.004 * sin(_t * 21.0) * smoothstep(-0.2, 0.3, sin(_t * 1.7))   # types, reads, types
		_layer(tgt, wt, 0, Vector3(0.075 + 0.8 * float(o["px"]), 1.27 + tap, 0.30), w, 0.25)
	return b

func _make_phone() -> void:   # on the left palm, screen to the face
	_phone = Node3D.new()
	for p: Array in [[Vector3(0.050, 0.118, 0.022), Vector3.ZERO, Color(0.13, 0.16, 0.30), false],
			[Vector3(0.036, 0.036, 0.004), Vector3(0, 0.025, -0.011), Color(0.55, 0.85, 0.45), true],
			[Vector3(0.036, 0.040, 0.004), Vector3(0, -0.025, -0.011), Color(0.62, 0.64, 0.70), false]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = p[2]
		if p[3]:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.material = m
		mi.mesh = bm
		mi.position = p[1]
		_phone.add_child(mi)
	var r: Dictionary = _rest["l"]
	var el: Node3D = joints["elbow_l"]
	_phone.position = (r["P"] as Vector3) - (r["E"] as Vector3) + Vector3(-0.012, -0.04, 0.030)
	_phone.rotation = Vector3(PI - 0.45, 0.0, 0.0)
	el.add_child(_phone)

# Hauling somebody along by the wrists: hips back, the back bent just so far that the arms are nearly straight, and a heave
# every second, in which the weight goes into it.
func _ov_drag(b: Array, o: Dictionary, foot: Array, tgt: Array, wt: Array) -> Array:
	var w := smoothstep(0.0, 1.0, _drw)
	var l := Vector3(0.15, 0.62, 0.50)
	var r := Vector3(-0.15, 0.62, 0.50)
	if _drag_l != Vector3.INF and _drag_r != Vector3.INF:
		var inv := model.global_transform.affine_inverse()
		l = inv * _drag_l
		r = inv * _drag_r
		if l.x < r.x:   # each hand takes the wrist on its side
			var x := l
			l = r
			r = x
	var go := clampf(_v / 0.5, 0.0, 1.0)
	var u := fposmod(_t, 1.1) / 1.1
	var heave := smoothstep(0.0, 0.28, u) * (1.0 - smoothstep(0.35, 0.95, u))
	var y := (l.y + r.y) * 0.5
	var z := (l.z + r.z) * 0.5
	var low := clampf((0.80 - y) / 0.5, 0.0, 1.0)
	var hip := lerpf(0.87, 0.70, low) - 0.035 * heave + ((b[0] as float) - 0.89) * 0.5 * go
	var pz := -0.10 - 0.05 * low - 0.07 * heave
	var S: Vector3 = _rest["l"]["S"]
	var long := S.distance_to(_rest["l"]["P"]) * (0.90 + 0.09 * heave)
	var side := absf(l.x - r.x) * 0.5 - S.x
	long = sqrt(maxf(long * long - side * side, 0.01))
	var lo := 0.10
	var hi := 1.35
	for n in 7:   # how far he has to bend down for it
		var sp := (lo + hi) * 0.5
		var dy := hip + 0.09 + (S.y - 1.02) * cos(sp) - S.z * sin(sp) - y
		var dz := pz + (S.y - 1.02) * sin(sp) + S.z * cos(sp) - z
		if dy * dy + dz * dz > long * long:
			lo = sp
		else:
			hi = sp
	var back := smoothstep(0.0, 0.12, fposmod(_t, 4.4) - 2.6) * (1.0 - smoothstep(0.75, 0.95, fposmod(_t, 4.4) - 2.6)) * go   # looks where he is going
	b[0] = lerpf(b[0], hip, w)
	b[1] = lerpf(b[1], pz, w)
	b[2] = lerpf(b[2], hi, w)
	b[3] = lerpf(b[3], -0.45 * hi - 0.18 * heave, w)
	b[4] = (b[4] as float) * (1.0 - w)
	o["ny"] = lerpf(o["ny"], 1.05 * back, w)
	o["sy"] = lerpf(o["sy"], 0.10 * back, w)
	o["sz"] = lerpf(o["sz"], 0.04 * sin(TAU * _phase) * go, w)
	for i in 2:
		var s := 1.0 - 2.0 * i
		foot[i] = (foot[i] as Vector3).lerp(Vector3(s * 0.05, 0.0, -0.06 + s * 0.13 * (1.0 - go)), w)   # braced while he stands
		_layer(tgt, wt, i, l if i == 0 else r, w, 0.35)
	return b

# ---------------- mirror

# How fast the body is really moved (model units), whoever moves it; sets the direction for the legs.
func _moved(dt: float) -> float:
	var d := global_position - _way_at if _way_at != Vector3.INF else Vector3.ZERO
	_way_at = global_position
	d.y = 0.0
	if dt > 0.0 and d.length() < 0.6:   # else: put somewhere else
		_way_v = _way_v.lerp(d / dt, 1.0 - exp(-dt * 12.0))
	var sp := _way_v.length()
	if sp < 0.08:
		return 0.0
	var l := global_basis.inverse() * _way_v / sp
	_way = Vector2(l.x, l.z)
	return sp / model.scale.x

# Each update from the other computer: feet, heading (the rig faces +z), speed.
func net_to(pos: Vector3, yaw: float, vel: Vector3) -> void:
	if _net_pos == Vector3.INF and not staged:
		global_position = pos
		rotation.y = yaw
	_net_pos = pos
	_net_yaw = yaw
	_net_vel = vel
	_net_gap = lerpf(_net_gap, clampf(_net_age, 0.015, 0.3), 0.2)
	_net_age = 0.0

func _net_move(dt: float) -> void:
	if _net_pos == Vector3.INF:
		return
	_net_age += dt
	var aim := _net_pos + _net_vel * minf(_net_age, _net_gap * 1.5)
	var k := 1.0 - exp(-dt * clampf(1.2 / _net_gap, 9.0, 60.0))
	global_position = aim if global_position.distance_to(aim) > 2.5 else global_position.lerp(aim, k)
	rotation.y = lerp_angle(rotation.y, _net_yaw, k)

func _tell(a: String) -> void:
	if not _net_in and not staged and has_connections("acted"):
		acted.emit(a, _data(a))

# What a copy needs to play the action: [heading, ...], plain values only.
func _data(a: String) -> Array:
	var d: Array = [snappedf(rotation.y, 0.001)]
	match a:
		"pickup": d.append_array([_what(_pending), model.global_transform * _grab_at])
		"putdown": d.append(_put_at)
		"grab": d.append(_grab_kind)
		"drink_cup": d.append(table_top)
		"pull_in": d.append(_arm_point())
		"jab", "hook", "uppercut": d.append_array([_bside, _bwind, _bcue, _bhead])
		"dodge", "box_hit": d.append_array([_bside, _bhead])
		"wipe": d.append(_wipe_secs)
		"shock_head", "shock_mouth", "shock_back": d.append(_gasp_t)
		"lie_down", "sit_up", "sit_wall", "get_on_feet", "pull_up": d.append_array([_flop, _wall, _ko, _from28, _at])
		"give": d.append(_give_at)
		"take": d.append_array([_give_at, _take_kind])
		"cheers": d.append(_meet)
		"pour": d.append_array([_pour_secs, _tap_at])
		"step_up", "step_down", "step_left", "step_right": d.append(_good)
		"step_end": d.append_array([_side_to, _give_at])
	return d

func net_act(action: String, data: Array) -> void:
	if staged:
		return
	_end_fx()
	_pending = null
	_grab_kind = ""
	_punch_target = null
	_mate = null
	_net_in = true
	_action = ""
	if not data.is_empty():
		_net_yaw = data[0]
	var d := func(i: int, def: Variant) -> Variant: return data[i] if data.size() > i else def
	var inv := model.global_transform.affine_inverse()
	match action:
		"pickup":
			_net_kind = d.call(1, [])
			_grab_at = inv * (d.call(2, model.global_transform * PICK) as Vector3)
		"putdown":
			_put_at = d.call(1, Vector3.INF)
			_grab_at = PICK if _put_at == Vector3.INF else inv * _put_at
		"grab": _grab_kind = d.call(1, "beer")
		"drink_cup": table_top = d.call(1, table_top)
		"pull_in": _give_at = d.call(1, Vector3.INF)
		"jab", "hook", "uppercut":
			_bside = d.call(1, 1)
			_bwind = d.call(2, 0.08)
			_bcue = d.call(3, 0.0)
			_bhead = d.call(4, false)
		"dodge", "box_hit":
			_bside = d.call(1, 1)
			_bhead = d.call(2, false)
		"wipe": _wipe_secs = d.call(1, 2.0)
		"shock_head", "shock_mouth", "shock_back": _gasp_t = d.call(1, 1.0)
		"lie_down", "sit_up", "sit_wall", "get_on_feet", "pull_up":
			_flop = d.call(1, 1.0)
			_wall = d.call(2, 0.3)
			_ko = d.call(3, false)
			_from28 = d.call(4, "lie_down")
		"give", "take":
			_give_at = d.call(1, Vector3.INF)
			_take_kind = d.call(2, "beer")
		"cheers": _meet = d.call(1, Vector3.INF)
		"pour":
			_pour_secs = d.call(1, 1.5)
			_tap_at = d.call(2, model.global_transform * Vector3(0.0, 1.17 / model.scale.y, 0.50))
		"step_up", "step_down", "step_left", "step_right": _good = d.call(1, true)
		"step_end":
			_side_to = d.call(1, 1.0)
			_give_at = d.call(2, Vector3.INF)
	_down = action == "knockdown"
	if action in KEYS_BOX:
		_stun_on = false
		_box_start(action)
	elif action in KEYS_1ST or action in KEYS11 or action in KEYS12 or action in KEYS13 or action in KEYS28 or action in KEYS_CO:
		_start(action, float(d.call(5, 0.0)) if action == "lie_down" else 0.0)
	else:
		_crossfade(0.15)
	_net_in = false

static func _what(item: Variant) -> Array:   # enough to make a thing again: [kind] or [catalogue type, colour, size]
	if item == null or not is_instance_valid(item):
		return []
	var n: Node3D = item
	return [str(n.get_meta("kind"))] if n.has_meta("kind") else (n.get_meta("made", []) as Array)

static func _made(what: Array) -> Node3D:
	if what.size() == 1:
		return make_item(str(what[0]))
	var n: Node3D = load("res://scripts/props/catalog.gd").make(str(what[0]), what[1], what[2])
	for b: Node in n.find_children("*", "CollisionObject3D", true, false):
		b.free()
	return n

func _stay() -> String:
	return _action if _action in STAY28 or _action == "knockdown" else ""

# Everything that lasts, in plain values. The same as long as nothing changes, so a mirror can compare it.
func net_state() -> Array:
	var on := 0
	var n := 0
	for f: bool in [talking, _box_on, _block_on, _stun_on, _cuffed, _text_on, _drag_on, _ready_on, _ko]:
		on |= int(f) << n
		n += 1
	var cig := 0
	if held_l != null and is_instance_valid(held_l):
		cig = 2 if (held_l.get_node("ember") as Node3D).visible else 1
		cig += 10 * floori(6.0 - float(held_l.get_meta("sips", 6.0)))   # ... and the drags finished, for a copy made late
	return [_style, _what(held), cig, on, dance_level, cheer_move, tempo, snappedf(_drunk, 0.02), snappedf(_ghost, 0.02), _stay(), _flop, _wall,
		_what(_carried), [_drag_l.snappedf(0.01), _drag_r.snappedf(0.01)] if _drag_on else [], pose.duplicate() if not staged else {}]

func net_apply(a: Array) -> void:
	_net = a
	_net_due = true
	if a.size() < 15 or staged:
		return
	_style = a[0]
	var on: int = a[3]
	talking = on & 1 != 0
	if cheer_move != str(a[5]) and _action == "":
		set_cheer(a[5], a[4])
	cheer_move = a[5]
	set_dance(a[4])
	tempo = a[6]
	set_drunk(a[7])
	if absf(_ghost - float(a[8])) > 0.001:
		set_ghost(a[8])
	var fight := [on & 2 != 0, on & 4 != 0, on & 8 != 0]
	if fight != [_box_on, _block_on, _stun_on] and _action == "":
		_crossfade(0.1)
	_box_on = fight[0]
	_block_on = fight[1]
	_stun_on = fight[2]
	set_cuffed(on & 16 != 0)
	texting(on & 32 != 0)
	drag_pose(on & 64 != 0)
	if on & 128 != 0 or _ready_on:
		dance_ready(on & 128 != 0)
	if not (a[13] as Array).is_empty():
		drag_hands(a[13][0], a[13][1])
	if (a[14] as Dictionary).is_empty():
		let_go()
	else:
		if pose.is_empty():
			_crossfade(0.3)
		pose = a[14]
	_net_stay(a[9], a[10], a[11], on & 256 != 0)
	_net_hands()

# Down on the floor or not: normally the action has said so already.
func _net_stay(stay: String, flop: float, wall: float, ko: bool) -> void:
	if stay == _stay():
		return
	if stay == "":
		if _at > 1.0:   # (else this is older than the action)
			_down = false
			_crossfade(0.35)
			_action = ""
	elif not _action in ["get_on_feet", "get_up", "pull_up"]:
		_flop = flop
		_wall = wall
		_ko = ko
		_net_in = true
		_down = stay == "knockdown"
		_start(stay, 9.0)
		_net_in = false

func _net_hands() -> void:
	if staged or _net.size() < 15 or (_action in HANDLING and _at < 1.5):   # as soon as the hands are done
		return
	_net_due = false
	if _what(held) != _net[1]:
		if held != null and is_instance_valid(held):
			held.queue_free()
		held = null
		if not (_net[1] as Array).is_empty():
			held = _made(_net[1])
			_hang(held)
	var cig := (_net[2] as int) % 10
	if cig == 0:
		drop_cigarette()
	elif held_l == null:
		held_l = make_item("cigarette")
		_hang(held_l)
	if held_l != null and cig == 2:
		(held_l.get_node("ember") as Node3D).visible = true
	var left := 6.0 - float((_net[2] as int) / 10)
	if held_l != null and not held_l.has_meta("told") and left < float(held_l.get_meta("sips", 6.0)):
		held_l.set_meta("sips", left)
		burn(held_l, left / 6.0)
	if _net_load != _net[12]:
		_net_load = _net[12]
		carry(_made(_net_load) if not _net_load.is_empty() else null)
