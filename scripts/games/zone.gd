# The room beer pong and rage cage need: the table plus the floor its players and the camera use. No bottles in there:
# whoever puts one down asks blocks() / out() first, and a game that the player joins clears what is left (clear()).
extends RefCounted

const Catalog = preload("res://scripts/props/catalog.gd")
const TYPES := ["beer_pong", "rage_cage"]
const MARGIN := 1.0

# The table whose room p is in, or null. r: radius of the thing standing at p.
static func table_at(tree: SceneTree, p: Vector3, r := 0.1) -> Node3D:
	for n: Node in tree.get_nodes_in_group("furniture"):
		if n.get_meta("type", "") in TYPES:
			var l: Vector3 = (n as Node3D).to_local(p)
			var s: Vector3 = Catalog.items()[n.get_meta("type")].size
			if l.y > -0.5 and l.y < 2.0 and absf(l.x) < s.x * 0.5 + MARGIN + r and absf(l.z) < s.z * 0.5 + MARGIN + r:
				return n
	return null

static func blocks(tree: SceneTree, p: Vector3, r := 0.1) -> bool:
	return table_at(tree, p, r) != null

# The nearest point beside that room (same height).
static func out(tree: SceneTree, p: Vector3) -> Vector3:
	var n := table_at(tree, p)
	if n == null:
		return p
	var l := n.to_local(p)
	var s: Vector3 = Catalog.items()[n.get_meta("type")].size
	var half := Vector2(s.x, s.z) * 0.5 + Vector2.ONE * (MARGIN + 0.2)
	if half.x - absf(l.x) < half.y - absf(l.z):
		l.x = half.x * (1.0 if l.x >= 0.0 else -1.0)
	else:
		l.z = half.y * (1.0 if l.z >= 0.0 else -1.0)
	return n.to_global(l)

static func clear(table: Node3D) -> void:
	for n: Node in table.get_tree().get_nodes_in_group("empties"):
		if n is Node3D and table_at(table.get_tree(), (n as Node3D).global_position) == table:
			n.queue_free()
