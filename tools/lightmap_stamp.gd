extends SceneTree
## Lightmap freshness stamps. A stamp is a signature of the imported map model (mesh names, bounds, index
## counts and every vertex position to the millimeter) saved as maps/lightmaps/<id>.stamp when the lightmap is baked.
## The exported .glb bytes change on every export even when nothing moved, so the file hash cannot be used.
##   godot --headless -s tools/lightmap_stamp.gd -- write <map id>   (tools/bake_lightmap.sh runs this after a bake)
##   godot --headless -s tools/lightmap_stamp.gd -- list             (fresh / STALE / UNSTAMPED for each Blender map)
## tests/map_test.gd prints a NOTE for stale lightmaps; it does not fail, because Linux cannot bake.

const GRID_SHIFT := Vector3(0.637, 0.637, 0.637)      # Millimeters.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "write":
		var model := _load_model(args[1])
		if model == null:
			printerr("Model not found: res://models/maps/%s.glb" % args[1])
			quit(1)
			return
		var f := FileAccess.open(stamp_path(args[1]), FileAccess.WRITE)
		f.store_line(signature(model))
		f.close()
		model.free()
		print("STAMP %s written" % args[1])
		quit(0)
	elif args.size() == 1 and args[0] == "list":
		var stale := 0
		for info in MapList.LIST:
			var model := _load_model(info.id)
			if model == null:
				continue                  # Hand-built CSG maps have no Blender model.
			var st := status(info.id, model)
			model.free()
			print("%-10s %s" % [info.id, {"fresh": "fresh", "stale": "STALE", "unstamped": "UNSTAMPED"}[st]])
			if st != "fresh":
				stale += 1
		print("%d lightmap(s) need a bake: bash tools/bake_lightmap.sh <id>" % stale if stale else "All lightmaps are fresh.")
		quit(0)
	else:
		printerr("usage: godot --headless -s tools/lightmap_stamp.gd -- write <map id> | list")
		quit(1)


static func stamp_path(id: String) -> String:
	return "res://maps/lightmaps/%s.stamp" % id


static func _load_model(id: String) -> Node:
	var path := "res://models/maps/%s.glb" % id
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate()


## Signature of every mesh under model: order-independent, unaffected by vertex order inside a mesh.
static func signature(model: Node) -> String:
	var parts := PackedStringArray()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != model and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var mesh := mi.mesh
		if mesh == null:
			continue
		var box := xf * mesh.get_aabb()
		var line := "%s|%.3f,%.3f,%.3f|%.3f,%.3f,%.3f" % [mi.name, box.position.x, box.position.y, box.position.z,
				box.size.x, box.size.y, box.size.z]
		for s in mesh.get_surface_count():
			line += "|%d/%d/%d" % [mesh.surface_get_array_len(s), mesh.surface_get_array_index_len(s),
					_positions(xf * (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array))]
		parts.append(line)
	parts.sort()
	return "\n".join(parts).sha256_text()


## Order-independent hash of vertex positions, so that a part moved inside its mesh counts as a change.
## GRID_SHIFT keeps rounded design sizes (62.5 mm) off the border between two steps, where float noise would flip them.
static func _positions(verts: PackedVector3Array) -> int:
	var sum := 0
	for v in verts:
		sum += hash(Vector3i((v * 1000.0 + GRID_SHIFT).floor()))
	return sum


## "fresh", "stale" (model changed since the bake) or "unstamped" (baked before stamps existed).
static func status(id: String, model: Node) -> String:
	if not FileAccess.file_exists(stamp_path(id)):
		return "unstamped"
	return "fresh" if FileAccess.get_file_as_string(stamp_path(id)).strip_edges() == signature(model) else "stale"
