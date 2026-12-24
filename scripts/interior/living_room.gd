# Living room (2nd floor): grey carpet, white slanted ceiling (built by the roof), honey-brown wooden supports.
# The room runs east to the facade band, so the steep roof slope shows as a ceiling rising from ~1.5 m
# up to the purlin (photo living_room.JPG). Furniture comes from data/furniture.json.
# Spec: docs/house_interior.md. Called once from house_builder.gd: build(h), h = the House node.
extends RefCounted

const L = preload("res://scripts/house_layout.gd")
const PartyRoom = preload("res://scripts/interior/party_room.gd")

static func build(h) -> void:
	const LV := 2
	var r: Array = L.room(LV, "Living room")
	if r.is_empty() or not h.shows(LV):
		return
	var base := L.base(LV)
	var x1: float = r[0]
	var z1: float = r[1]
	var x2: float = minf(r[2], L.W - 0.125)   # east face: the facade band
	var z2: float = r[3]
	# Grey carpet overlay over the room rect (runs under the chimney, which interpenetrates).
	h._box(Vector3(x1, base, z1), Vector3(x2, base + 0.01, z2), "carpet", false)

	# Purlin 0.28 x 0.34 along z just west of the gambrel break; top hidden between soffit and slate.
	var px: float = L.ROOF[3][0] - 0.07
	var top: float = minf(h._roof_y(px - 0.14), h._roof_y(px + 0.14)) - 0.035
	# Cross ties 0.22 x 0.26: from inside the bathroom wall to inside the purlin, underside at base + 4.25.
	var ty := base + 4.25
	# Purlin at tie height (note 31) so the ties run into it; the lining above closes up to the roof.
	h._box(Vector3(px - 0.14, ty - 0.04, z1 - 0.05), Vector3(px + 0.14, ty + 0.30, z2 - 0.05), "beam")
	for dz: float in [4.2, 6.5]:
		var z := z1 + dz
		h._box(Vector3(x1 + 0.02, ty, z - 0.11), Vector3(px, ty + 0.26, z + 0.11), "beam")

	# Post against the west wall under the first tie. It also covers the joint of the two wall pieces that meet at
	# z1 + 4.1 (snapped T-junctions there showed as a column of dark specks).
	h._box(Vector3(x1 - 0.02, base - 0.02, z1 + 4.03), Vector3(x1 + 0.2, h._roof_y(x1 + 0.2) - 0.06, z1 + 4.37), "beam")

	# Post-and-rail frame (posts 0.16, rail 0.18 x 0.12, top at base + 1.1) standing ~1 m in front of the
	# low end of the slope, like the photo.
	var fx := x2 - 1.0
	var rail_top := base + 1.1
	var n := 6
	var za := z1 + 0.1   # first post against the north end wall (note 44)
	var zb := minf(z2 - 1.85, z1 + 7.3)
	for i in n:
		var z: float = lerpf(za, zb, float(i) / (n - 1))
		# Post top sits inside the rail (no coplanar top face); foot sinks into the floor.
		h._box(Vector3(fx - 0.08, base - 0.02, z - 0.08), Vector3(fx + 0.08, rail_top - 0.05, z + 0.08), "beam")
	# Rail slightly wider than the posts so side faces are not coplanar.
	h._box(Vector3(fx - 0.09, rail_top - 0.12, z1 - 0.05), Vector3(fx + 0.09, rail_top, zb + 0.1), "beam")   # into the wall

	# The slope lands on the rail (note 18): a knee panel just behind the posts closes the space under the rail,
	# and a slanted plaster lining runs from the rail top up into the purlin, so the low space behind is sealed
	# off. Both run the full room depth into the end walls and follow L.ROOF (the editor's roof tab).
	var ze1 := z1 - 0.06
	var ze2 := z2 + 0.06
	h._box(Vector3(fx + 0.06, base - 0.02, ze1), Vector3(fx + 0.12, rail_top - 0.02, ze2), "plaster")
	var lo := Vector2(fx + 0.07, rail_top - 0.03)    # bottom edge: buried in the rail / knee panel
	var hi := Vector2(px + 0.05, h._roof_y(px + 0.05) - 0.01)   # top edge: between soffit and slate
	var tris := PackedVector3Array()
	var nu := 4
	var nz := maxi(1, ceili(ze2 - ze1))   # ~1 m cells against the affine warp
	for i in nu:
		var a := lo.lerp(hi, float(i) / nu)
		var b := lo.lerp(hi, float(i + 1) / nu)
		for k in nz:
			var za_ := lerpf(ze1, ze2, float(k) / nz)
			var zb_ := lerpf(ze1, ze2, float(k + 1) / nz)
			h._quad(tris, Vector3(a.x, a.y, za_), Vector3(b.x, b.y, za_), Vector3(b.x, b.y, zb_), Vector3(a.x, a.y, zb_))
	var behind := Vector3(fx + 0.6, rail_top + 0.3, (z1 + z2) * 0.5)   # a point in the sealed space
	# Collides (two-sided concave): without it the player's head goes through and sees behind the lining. The
	# capsule (r 0.3, eye 0.2 above its upper centre) then keeps the camera >= 0.1 m off the plaster.
	h._tri_mesh(tris, "plaster", true, behind)

	# Rope lights, party lights, haze and the darker environment (note 53).
	var party := PartyRoom.new()
	party.house = h
	party.lo = Vector3(x1, base, z1)
	party.hi = Vector3(x2, base + 4.6, z2)
	party.ty = ty
	party.px = px
	party.rail = Vector3(fx - 0.09, rail_top - 0.12, zb + 0.1)
	h.add_child(party)
