# Thicker fog while the camera is outside (garden, street, balconies). Node in scenes/main.tscn. The rooms keep the
# environment's own fog; interior/party_room.gd blends its own on top, so this only writes while its share is above 0.
extends Node

const Rooms = preload("res://scripts/rooms.gd")
const DENSITY := 0.03
const SKY := 0.25

var _env: Environment
var _in := Vector2.ZERO   # (density, sky) indoors
var _k := 0.0

func _ready() -> void:
	process_priority = 10   # after the party rooms have read the environment
	_env = (get_parent().get_node("WorldEnvironment") as WorldEnvironment).environment
	_in = Vector2(_env.fog_density, _env.fog_sky_affect)

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var key := Rooms.room_at(cam.global_position - Vector3(0, 1.0, 0))
	var out := key == "" or Rooms.is_balcony(key)
	var was := _k
	_k = move_toward(_k, 1.0 if out else 0.0, dt * (1.5 if out else 4.0))   # quicker off than a party room's fog comes on
	if _k > 0.0 or was > 0.0:
		_env.fog_density = lerpf(_in.x, DENSITY, _k)
		_env.fog_sky_affect = lerpf(_in.y, SKY, _k)

func _exit_tree() -> void:   # the environment resource outlives a scene reload
	_env.fog_density = _in.x
	_env.fog_sky_affect = _in.y
