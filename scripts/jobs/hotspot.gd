# Interaction volume for jobs. The player's click raycast (collide_with_areas) finds interact() here and calls
# on_interact. Layer 10 only, mask 0: nothing collides with it, it never blocks walking or the navmesh.
#   const Hotspot = preload("res://scripts/jobs/hotspot.gd")
#   Hotspot.make(prop_node, Vector3(0.5, 0.3, 0.4), Vector3(0, 0.15, 0), _on_receiver, "Pick up receiver")
# While the crosshair is on it, what stands in the click box lights up (highlight.gd). To choose that yourself, set
#   spot.set_meta("glow", node)      # or an Array of nodes: all meshes under them light up. [] = nothing does.
extends Area3D

const LAYER := 1 << 9

var on_interact: Callable
var hint := ""   # shown by the HUD while the crosshair is on it

static func make(parent: Node3D, size: Vector3, offset: Vector3, cb: Callable, hint_ := "") -> Area3D:
	var a := Area3D.new()
	a.set_script(load("res://scripts/jobs/hotspot.gd"))
	a.name = "Hotspot"
	a.collision_layer = LAYER
	a.collision_mask = 0
	a.monitoring = false
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	a.add_child(cs)
	a.position = offset
	a.set("on_interact", cb)
	a.set("hint", hint_)
	a.add_to_group("hotspots")
	if Net.client():   # co-op: the host's spots are copied here (net/mirror.gd), our own would do nothing
		a.collision_layer = 0
	parent.add_child(a)
	return a

# Co-op client: the copy of a host's spot. set_meta("net_local", true) on a spot = only for this computer, never copied.
static func copy(size: Vector3, hint_: String, cb: Callable) -> Area3D:
	var home := Node3D.new()
	var a := make(home, size, Vector3.ZERO, cb, hint_)
	home.remove_child(a)
	home.free()
	a.remove_from_group("hotspots")
	a.collision_layer = LAYER
	return a

func interact() -> void:
	if on_interact.is_valid():
		on_interact.call()
