# Warm ceiling light per room (no shadows) + a porch light at the front door.
# Called once from house_builder.gd: build(h), h = the House node.
extends RefCounted

const L = preload("res://scripts/house_layout.gd")
const Bake = preload("res://scripts/interior/bake.gd")   # lamp spots + colours (the baked half of the light)

static func build(h) -> void:
	var top := L.LEVELS.size() - 1
	for i in L.LEVELS.size():
		if not h.shows(i):
			continue
		var lv: Dictionary = L.LEVELS[i]
		var rooms: Dictionary = lv.rooms
		for name in rooms:
			if name == "Balcony":
				continue
			if i == 2 and name == "Living room":
				continue                                   # club-dark: interior/party_room.gd lights it
			var r: Array = rooms[name]
			var w: float = r[2] - r[0]
			var d: float = r[3] - r[1]
			var y: float = L.base(i) + (L.wall_h(i) - 0.3 if i < top else 2.9)
			# range capped so it never reaches the floor of the level below (no shadows: it would light through slabs)
			var lk: Array = Bake.look(i, name)
			var spots: Array = Bake.lamps(i, name, r)
			for p: Array in spots:
				var lt := _omni(h, Vector3(p[0], y, p[1]), minf(maxf(w, d) * 0.75 + 2.0, 5.4), 0.72 if spots.size() > 1 else (0.5 if i == 1 and name == "Room 5" else 0.9), lk[1])   # Nico's room: party light
				_register(lt, i, name)
				if i == 2 and name == "Room 8":
					lt.visible = false                         # starts off: its wall switch turns it on
					lt.set_meta("is_on", false)
		if i < top:   # wall lamp over the stair landing
			_register(_omni(h, Bake.stair_lamp(i) + Vector3(0.35, 0.05, 0), 4.6, 0.8, Bake.WARM), i, "stairs")
	# porch light under the entrance canopy, beside the front door (west wall, door at z = 10.875)
	if h.shows(0):
		_omni(h, Vector3(L.X0 - 0.6, 2.45, 10.9), 6.0, 1.0, Color(1.0, 0.72, 0.4))

static func _register(l: OmniLight3D, i: int, name: String) -> void:
	l.add_to_group("lights_%d_%s" % [i, name])   # found by props/switch.gd
	l.add_to_group("house_lights")   # interior/party_room.gd fades the ones that shine into the living room

static func _omni(h, pos: Vector3, range_m: float, energy: float, c: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = range_m
	l.light_energy = energy
	l.light_color = c
	l.shadow_enabled = false
	h.add_child(l)
	return l
