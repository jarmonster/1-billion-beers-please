extends "res://scripts/tools/clips/base.gd"
# A passed-out guest pulled by the wrists along the ground floor hallway (drag_guest.gd, with a stand-in for its job).
# Outside: the body's drag_pose / drag_hands on the guest's real wrists.

const DragGuest = preload("res://scripts/jobs/drag_guest.gd")
const Ragdoll = preload("res://scripts/character/ragdoll.gd")

class Job extends Node:
	var _ph := ""
	func _tread(_p: Vector3) -> float:
		return NAN
	func _flash(_text: String, _secs := 1.0) -> void:
		pass
	func _antics(_dt: float) -> void:
		pass
	func _crowd() -> Node:
		return null

const LIES := Vector3(8.2, 0.0, 7.7)
const SPEED := 0.55

var victim: CharacterBody3D
var drag: Node
var job := Job.new()
var cam_off := Vector3(0.6, 2.0, 0.0)
const CAM_Z := 9.5

func stage() -> void:
	add_child(job)
	clear_hall()
	place(LIES + Vector3(-2.0, 0, 0), -90.0, -20.0)
	victim = guest(LIES, 90.0, 41)
	victim.lie_down()
	await wait(2.6)
	_frame()

func clear_hall() -> void:   # the beer pong table stands in the way
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == "beer_pong":
			n.queue_free()

func _frame() -> void:
	_at_mid(LIES + Vector3(-0.7, 0, 0))

func _at_mid(mid: Vector3) -> void:
	look(Vector3(mid.x, 0, CAM_Z) + Vector3(cam_off.x, cam_off.y, 0), mid + Vector3(0, 0.55, 0), 58.0)

func start_drag() -> void:
	drag = DragGuest.new()
	add_child(drag)
	drag.start(job, player, victim)

func tick(dt: float) -> void:
	if drag == null or not is_instance_valid(drag) or drag.doll == null or drag.is_queued_for_deletion():
		return
	if drag.ph == "pick":   # (player.gd walks there by itself when somebody leans; pinned here, so by hand)
		player.global_position = player.global_position.move_toward(drag._stand, 2.0 * dt)
		player.look_at_point(drag.puck.global_position + Vector3(0, 0.3, 0), 0.2)
	else:
		player.global_position += -drag._u * SPEED * dt
		player.look_at_point(drag.puck.global_position + Vector3(0, 0.35, 0), 0.2)
	body.drag_pose(drag.t > 0.3 or drag.ph == "walk")
	body.drag_hands(drag.doll.at[Ragdoll.WL], drag.doll.at[Ragdoll.WR])
	var mid: Vector3 = (player.global_position + drag.puck.global_position) * 0.5
	_at_mid(mid)

func act() -> void:
	await wait(0.4)
	start_drag()
	await wait(6.0)
