# Catalogue category "posters" (see catalog.gd for the module contract). Wall decor: back at z = 0, y up from 0.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const ITEMS := {
	"poster_sunset": {"name": "Poster: sunset", "size": Vector3(0.5, 0.7, 0.03), "colorable": true, "color": Color(0.15, 0.12, 0.1), "solid": false, "wall": true},
	"poster_mountain": {"name": "Poster: mountains", "size": Vector3(0.6, 0.45, 0.03), "colorable": true, "color": Color(0.9, 0.9, 0.85), "solid": false, "wall": true},
	"poster_circles": {"name": "Poster: circles", "size": Vector3(0.5, 0.5, 0.03), "colorable": true, "color": Color(0.1, 0.1, 0.1), "solid": false, "wall": true},
	"poster_stripes": {"name": "Poster: stripes", "size": Vector3(0.4, 0.6, 0.03), "colorable": true, "color": Color(0.8, 0.8, 0.8), "solid": false, "wall": true},
}

static func _image(type: String) -> ImageTexture:
	var w := 32
	var h := 40
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var u := float(x) / w
			var v := float(y) / h
			var col := Color.WHITE
			match type:
				"poster_sunset":
					col = Color(0.95, 0.55 - v * 0.3, 0.2 + v * 0.3).lerp(Color(0.2, 0.15, 0.4), clampf(v * 1.3 - 0.2, 0.0, 1.0)) if v < 0.65 else Color(0.08, 0.1, 0.2)
					if v < 0.65 and (u - 0.5) * (u - 0.5) + (v - 0.4) * (v - 0.4) * 1.6 < 0.04:
						col = Color(1.0, 0.9, 0.4)
					if v >= 0.65 and int(v * 40) % 3 == 0:
						col = Color(0.9, 0.5, 0.25)
				"poster_mountain":
					col = Color(0.55, 0.75, 0.95).lerp(Color(0.95, 0.9, 0.8), v)
					var m1 := 0.55 - absf(u - 0.3) * 1.1
					var m2 := 0.45 - absf(u - 0.75) * 0.9
					var top := maxf(m1, m2)
					if 1.0 - v < top + 0.15:
						col = Color(0.3, 0.35, 0.45)
						if 1.0 - v > top + 0.05 - 0.2 and top > 0.4:
							col = Color(0.95, 0.95, 1.0)
					if v > 0.85:
						col = Color(0.2, 0.45, 0.25)
				"poster_circles":
					col = Color(0.95, 0.9, 0.8)
					var cs: Array = [[0.3, 0.3, 0.22, Color(0.85, 0.2, 0.2)], [0.65, 0.5, 0.28, Color(0.2, 0.4, 0.8)], [0.4, 0.78, 0.15, Color(0.95, 0.75, 0.2)]]
					for ci: Array in cs:
						var dx := (u - float(ci[0])) * 0.8
						var dy := (v - float(ci[1])) * 1.0
						if sqrt(dx * dx + dy * dy) < float(ci[2]) * 0.8:
							col = ci[3]
				"poster_stripes":
					var band := int(v * 10)
					var pal: Array = [Color(0.15, 0.2, 0.4), Color(0.95, 0.9, 0.8), Color(0.8, 0.25, 0.2), Color(0.95, 0.8, 0.3), Color(0.2, 0.5, 0.45)]
					col = pal[band % 5]
					if absf(u - 0.5) < 0.04:
						col = Color(0.1, 0.1, 0.1)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var f := 0.04     # frame width
	var dz := 0.03
	var c := p.color
	# image panel (recessed behind the frame front)
	var sm := ShaderMaterial.new()
	sm.shader = Prop.SHADER
	sm.set_shader_parameter("tex", _image(type))
	sm.set_shader_parameter("decal", Vector2(w - f, h - f))   # the picture once over the panel
	sm.set_shader_parameter("tint", Vector3(1, 1, 1))
	sm.set_shader_parameter("exact_depth", false)
	var bm := BoxMesh.new()
	bm.size = Vector3(w - f, h - f, dz * 0.7)
	var mi := p.mesh(bm, "plaster", Color.WHITE, Transform3D(Basis(), Vector3(0, h / 2, dz * 0.35)))
	mi.material_override = sm
	mi.position = Vector3(0, h / 2, dz * 0.35)
	p.box(Vector3(-w / 2, 0, 0), Vector3(w / 2, f, dz), "oak", c, false)
	p.box(Vector3(-w / 2, h - f, 0), Vector3(w / 2, h, dz), "oak", c, false)
	p.box(Vector3(-w / 2, 0, 0), Vector3(-w / 2 + f, h, dz), "oak", c, false)
	p.box(Vector3(w / 2 - f, 0, 0), Vector3(w / 2, h, dz), "oak", c, false)
