# What time of day it is outside: "night" (the party, the game as it always was), "dusk" (act 1), "morning" (act 3).
#   Daylight.apply(main, "dusk")               as soon as main.tscn is instantiated, before it enters the tree if possible
#   Daylight.mix(main, "night", "morning", k)  for films, every frame
# The environment and the sky outlive a scene change: every night starts with apply(main, "night") (intro/loader.gd).
extends RefCounted

const TIMES := {
	"night": {"top": Color(0.008, 0.012, 0.04), "horizon": Color(0.05, 0.075, 0.15), "glow": Color(0.28, 0.14, 0.07), "ground": Color(0.02, 0.03, 0.05),
		"night": 1.0, "ambient": Color(0.3, 0.38, 0.58), "ambient_e": 0.8, "fog": Color(0.06, 0.08, 0.14), "fog_d": 0.018,
		"sun": Color(0.68, 0.78, 1.0), "sun_e": 0.38, "sun_at": Vector3(-50, -35, 0), "room": Vector3.ZERO},
	"dusk": {"top": Color(0.09, 0.10, 0.27), "horizon": Color(0.72, 0.33, 0.16), "glow": Color(0.9, 0.42, 0.16), "ground": Color(0.10, 0.07, 0.07),
		"night": 0.15, "ambient": Color(0.56, 0.44, 0.46), "ambient_e": 0.9, "fog": Color(0.30, 0.18, 0.16), "fog_d": 0.012,
		"sun": Color(1.0, 0.62, 0.36), "sun_e": 0.6, "sun_at": Vector3(-16, -62, 0), "room": Vector3(0.10, 0.065, 0.05)},
	"morning": {"top": Color(0.20, 0.40, 0.72), "horizon": Color(0.76, 0.79, 0.82), "glow": Color(0.45, 0.36, 0.2), "ground": Color(0.24, 0.27, 0.22),
		"night": 0.0, "ambient": Color(0.70, 0.77, 0.88), "ambient_e": 1.05, "fog": Color(0.60, 0.66, 0.73), "fog_d": 0.009,
		"sun": Color(1.0, 0.92, 0.76), "sun_e": 1.05, "sun_at": Vector3(-26, 118, 0), "room": Vector3(0.28, 0.29, 0.30)},
}

static func apply(main: Node, time: String) -> void:
	mix(main, time, time, 0.0)

static func mix(main: Node, from: String, to: String, k: float) -> void:
	var a: Dictionary = TIMES[from]
	var b: Dictionary = TIMES[to]
	var env: Environment = (main.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sky: ShaderMaterial = env.sky.sky_material
	for p: String in ["top", "horizon", "glow", "ground"]:
		sky.set_shader_parameter(p + "_color", (a[p] as Color).lerp(b[p], k))
	sky.set_shader_parameter("night", lerpf(a.night, b.night, k))
	RenderingServer.global_shader_parameter_set("day_light", (a.room as Vector3).lerp(b.room, k))
	var amb: Color = (a.ambient as Color).lerp(b.ambient, k)
	var amb_e := lerpf(a.ambient_e, b.ambient_e, k)
	var fog: Color = (a.fog as Color).lerp(b.fog, k)
	var fog_d := lerpf(a.fog_d, b.fog_d, k)
	env.ambient_light_color = amb
	env.ambient_light_energy = amb_e
	env.fog_light_color = fog
	env.fog_density = fog_d
	var of: Node = main.get_node_or_null("OutsideFog")   # it goes back to these inside
	if of != null and of.get("_env") != null:
		of._in.x = fog_d
	for n: Node in main.get_node("House").get_children():
		if n is DirectionalLight3D:
			n.light_color = (a.sun as Color).lerp(b.sun, k)
			n.light_energy = lerpf(a.sun_e, b.sun_e, k)
			var qa := Quaternion.from_euler((a.sun_at as Vector3) * PI / 180.0)
			n.quaternion = qa.slerp(Quaternion.from_euler((b.sun_at as Vector3) * PI / 180.0), k)
		elif n.get("day") != null and n.get("_saved") is Dictionary:   # interior/party_room.gd
			n.day = 1.0 - lerpf(a.night, b.night, k)
			if not (n._saved as Dictionary).is_empty():
				_party_room(n, amb, amb_e, fog, fog_d)

static func _party_room(n: Node, amb: Color, amb_e: float, fog: Color, fog_d: float) -> void:
	n._saved.merge({"ambient_light_color": amb, "ambient_light_energy": amb_e, "fog_light_color": fog, "fog_density": fog_d}, true)
	n._env_party = -1.0   # blend anew
