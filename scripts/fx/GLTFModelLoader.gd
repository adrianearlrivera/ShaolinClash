class_name GLTFModelLoader
extends RefCounted

## Loads and caches Mesh resources from Blender-exported .glb files.
## Supports both imported PackedScenes (editor / exported builds) and direct
## GLTFDocument parsing (headless CLI / CI without prior .import cache).

static var _cache: Dictionary = {}


static func get_meshes(res_path: String) -> Dictionary:
	if _cache.has(res_path):
		return _cache[res_path] as Dictionary

	var meshes: Dictionary = {}
	var scene_root: Node = null

	if ResourceLoader.exists(res_path):
		var packed: Resource = ResourceLoader.load(res_path)
		if packed is PackedScene:
			scene_root = (packed as PackedScene).instantiate()

	if scene_root == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var err: Error = doc.append_from_file(abs_path, state)
			if err == OK:
				scene_root = doc.generate_scene(state)

	if scene_root != null:
		_collect_meshes(scene_root, meshes)
		scene_root.free()

	_cache[res_path] = meshes
	return meshes


static func get_first_mesh(res_path: String) -> Mesh:
	var meshes: Dictionary = get_meshes(res_path)
	for key in meshes.keys():
		var m: Variant = meshes[key]
		if m is Mesh:
			return m as Mesh
	return null


static func attach_mesh(
	parent: Node3D,
	mesh: Mesh,
	node_name: String,
	mat_map: Dictionary,
	fallback_mat: Material = null,
	pos: Vector3 = Vector3.ZERO,
	rot_deg: Vector3 = Vector3.ZERO,
	cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = cast_shadow

	var surf_count: int = mesh.get_surface_count()
	for s in range(surf_count):
		var src_mat: Material = mesh.surface_get_material(s)
		var slot_name: String = src_mat.resource_name if src_mat != null else ""
		var override_mat: Material = _resolve_material(slot_name, mat_map, fallback_mat)
		if override_mat != null:
			mi.set_surface_override_material(s, override_mat)

	parent.add_child(mi)
	return mi


static func attach_all_meshes(
	parent: Node3D,
	res_path: String,
	mat_map: Dictionary,
	fallback_mat: Material = null,
	cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
) -> Array[MeshInstance3D]:
	var created: Array[MeshInstance3D] = []
	var meshes: Dictionary = get_meshes(res_path)
	for key in meshes.keys():
		var m: Variant = meshes[key]
		if m is Mesh:
			var mi := attach_mesh(parent, m as Mesh, String(key), mat_map, fallback_mat, Vector3.ZERO, Vector3.ZERO, cast_shadow)
			created.append(mi)
	return created


static func _resolve_material(slot_name: String, mat_map: Dictionary, fallback_mat: Material) -> Material:
	if mat_map.has(slot_name):
		return mat_map[slot_name] as Material
	# Handle Blender duplicate suffixes like "Robe.001"
	var dot_idx: int = slot_name.find(".")
	if dot_idx > 0:
		var base_name: String = slot_name.substr(0, dot_idx)
		if mat_map.has(base_name):
			return mat_map[base_name] as Material
	return fallback_mat


static func _collect_meshes(node: Node, out: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out[String(mi.name)] = mi.mesh
	for child in node.get_children():
		_collect_meshes(child, out)
