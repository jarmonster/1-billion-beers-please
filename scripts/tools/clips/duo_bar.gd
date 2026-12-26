extends "res://scripts/tools/clips/base.gd"
# Two players behind the pallet bar (1st floor balcony), ten guests round both open sides.

const Bubble = preload("res://scripts/jobs/thought_bubble.gd")
const Duo = preload("res://scripts/character/duo.gd")
const Looks = preload("res://scripts/net/looks.gd")
const ME := Vector3(15.0, 3.0, 4.78)
const MATE := Vector3(15.63, 3.0, 5.11)
# [x, z]: two rows in front, the rest along the return leg
const SPOTS := [[14.6, 3.4], [15.25, 3.38], [15.95, 3.4], [16.6, 3.55], [14.55, 2.75], [17.35, 3.1],
	[16.9, 4.25], [16.88, 4.95], [17.5, 4.6], [14.3, 2.0]]

var mate: CharacterBody3D
var guests: Array = []
var signs := {}            # guest -> its bubbles (one per picture)
var views := {}

func stage() -> void:
	place(ME, 0.0, -14.0)
	views = Bubble.studio(self)
	for vp: SubViewport in views.values():
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mate = Character.new()
	mate.setup(Looks.look(3))
	scene.add_child(mate)
	mate.global_position = MATE
	mate.rotation.y = deg_to_rad(90.0)
	for i in SPOTS.size():
		var at := Vector3(SPOTS[i][0], 3.0, SPOTS[i][1])
		var g := guest(at, face_yaw(at, ME.lerp(MATE, 0.5)), 100 + i)
		g.set_talking(i % 3 == 1)
		guests.append(g)
	await wait(0.3)
	for i in guests.size():
		var want := "long" if i % 3 == 2 else "beer"
		signs[guests[i]] = []
		for host: Node in [scene, out_vp]:
			var b := Bubble.new()
			b.rank = 0 if i < 3 else 1
			b.urgency = 0.2 if i != 4 else 0.3
			host.add_child(b)
			b.setup(want, views, guests[i])
			signs[guests[i]].append(b)
	look(Vector3(16.25, 5.6, 2.45), Vector3(15.3, 3.75, 4.6), 78.0)

func served(g: Node3D) -> void:
	for b: Node in signs.get(g, []):
		b.pop()

func act() -> void:
	await wait(0.4)
	# the pour on one side ...
	mate.pour(3.0)
	# ... a beer on the other
	var b: Node3D = Catalog.make("beer_bottle")
	b.set_meta("item", "beer")
	player.hold(b)
	await wait(0.9)
	var first: CharacterBody3D = guests[1]
	player.look_at_point(first.global_position + Vector3(0, 1.3, 0), 0.4)
	await wait(0.6)
	body.gave.connect(func() -> void:
		var from: Transform3D = player.held.global_transform
		var n: Node3D = player.take()
		var item: Node3D = Character.make_item("beer")
		item.top_level = true
		first.add_child(item)
		first.held = item
		served(first)
		_layers(item, OUT_ONLY)
		Duo.pass_over(scene, n, from, first)   # in first person: across the bar, from hand to hand
		_layers(n, FP_ONLY)
		n.tree_exited.connect(func() -> void: _layers(item, 1)), CONNECT_ONE_SHOT)
	body.give_to(first)
	await wait(1.6)
	player.look_at_point(MATE + Vector3(0.35, 1.15, 0), 0.6)   # a look at the keg
	await wait(1.4)
	var second: CharacterBody3D = guests[2]
	mate.gave.connect(func() -> void:
		var item: Node3D = mate.held
		if item != null:
			mate.held = null
			item.reparent(second)
			item.top_level = true
			second.held = item
		served(second), CONNECT_ONE_SHOT)
	mate.give_to(second)
	await wait(0.5)
	player.look_at_point(second.global_position + Vector3(0, 1.3, 0), 0.5)
	await wait(1.6)
