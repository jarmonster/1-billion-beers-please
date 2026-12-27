# The figures of figures.py ($TMPDIR/acts/statues_c/*.json) -> data/statues/<type>.res, one mesh per colour (see bake.sh)
extends SceneTree

func _init() -> void:
	var from := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute("res://data/statues")
	for f: String in DirAccess.get_files_at(from):
		if not f.begins_with("statue_") or f.get_extension() != "json":
			continue
		var parts: Array = []
		for d: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(from + "/" + f)):
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var dv: Array = d.v
			var dn: Array = d.n
			for i in range(0, dv.size(), 3):
				v.append(Vector3(dv[i], dv[i + 1], dv[i + 2]))
				n.append(Vector3(dn[i], dn[i + 1], dn[i + 2]).normalized())
			a[Mesh.ARRAY_VERTEX] = v
			a[Mesh.ARRAY_NORMAL] = n
			a[Mesh.ARRAY_INDEX] = PackedInt32Array(d.i)
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			parts.append([Color(d.color[0], d.color[1], d.color[2]), m])
		var r := Resource.new()
		r.set_meta("parts", parts)
		print(f, " ", error_string(ResourceSaver.save(r, "res://data/statues/%s.res" % f.get_basename(), ResourceSaver.FLAG_COMPRESS)))
	quit()
