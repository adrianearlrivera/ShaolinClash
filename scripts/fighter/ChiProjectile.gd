class_name ChiProjectile
extends Area3D

@export var speed: float = 13.0
@export var damage: float = 16.0
@export var hit_radius: float = 0.88
@export var max_lifetime: float = 2.0
@export var hitstun: float = 0.42
@export var knockback: Vector3 = Vector3(6.0, 2.8, 0.0)

var direction: int = 1
var move_direction: Vector3 = Vector3.RIGHT
var chi_color: Color = Color(1.0, 0.78, 0.2)
var owner_fighter: Node3D = null
var target_fighter: Node3D = null

var _elapsed: float = 0.0
var _trail_timer: float = 0.0
var _has_hit: bool = false

var _visual_root: Node3D = null
var _ring_a: MeshInstance3D = null
var _ring_b: MeshInstance3D = null
var _core_mesh: MeshInstance3D = null
var _shell_mesh: MeshInstance3D = null
var _light: OmniLight3D = null


func setup(p_owner: Node3D, p_target: Node3D, p_dir: int, p_color: Color, p_damage: float = 16.0, p_dir_vec: Vector3 = Vector3.ZERO) -> void:
	owner_fighter = p_owner
	target_fighter = p_target
	if p_dir_vec.length_squared() > 0.001:
		var flat := Vector3(p_dir_vec.x, 0.0, p_dir_vec.z)
		if flat.length_squared() > 0.001:
			move_direction = flat.normalized()
		else:
			move_direction = p_dir_vec.normalized()
		direction = 1 if move_direction.x >= 0.0 else -1
	else:
		direction = 1 if p_dir >= 0 else -1
		move_direction = Vector3(float(direction), 0.0, 0.0)
	chi_color = p_color
	damage = p_damage
	if _visual_root != null:
		_visual_root.rotation.y = atan2(-move_direction.z, move_direction.x)
	_apply_color()


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	monitorable = false
	_build_visuals()
	_apply_color()


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	# Bright inner core
	_core_mesh = MeshInstance3D.new()
	var core_sphere := SphereMesh.new()
	core_sphere.radius = 0.24
	core_sphere.height = 0.48
	core_sphere.radial_segments = 5
	core_sphere.rings = 2
	_core_mesh.mesh = core_sphere
	_core_mesh.scale = Vector3(1.25, 0.92, 0.92)
	_visual_root.add_child(_core_mesh)

	# Outer glowing Chi shell
	_shell_mesh = MeshInstance3D.new()
	var shell_sphere := SphereMesh.new()
	shell_sphere.radius = 0.40
	shell_sphere.height = 0.80
	shell_sphere.radial_segments = 5
	shell_sphere.rings = 2
	_shell_mesh.mesh = shell_sphere
	_shell_mesh.scale = Vector3(1.38, 1.0, 1.0)
	_visual_root.add_child(_shell_mesh)

	# Swirling energy rings
	_ring_a = MeshInstance3D.new()
	var torus_a := TorusMesh.new()
	torus_a.inner_radius = 0.34
	torus_a.outer_radius = 0.44
	torus_a.rings = 6
	torus_a.ring_segments = 4
	_ring_a.mesh = torus_a
	_ring_a.rotation_degrees = Vector3(25.0, 0.0, 90.0)
	_visual_root.add_child(_ring_a)

	_ring_b = MeshInstance3D.new()
	var torus_b := TorusMesh.new()
	torus_b.inner_radius = 0.26
	torus_b.outer_radius = 0.34
	torus_b.rings = 6
	torus_b.ring_segments = 4
	_ring_b.mesh = torus_b
	_ring_b.rotation_degrees = Vector3(-35.0, 45.0, 75.0)
	_visual_root.add_child(_ring_b)

	# Dynamic glow light
	_light = OmniLight3D.new()
	_light.light_energy = 2.6
	_light.omni_range = 4.2
	_light.light_color = chi_color
	_visual_root.add_child(_light)


func _apply_color() -> void:
	if _core_mesh == null:
		return

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = chi_color.lightened(0.65)
	_core_mesh.material_override = core_mat

	var shell_mat := StandardMaterial3D.new()
	shell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shell_mat.albedo_color = Color(chi_color.r, chi_color.g, chi_color.b, 0.58)
	_shell_mesh.material_override = shell_mat

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.albedo_color = Color(chi_color.r, chi_color.g, chi_color.b, 0.82)
	_ring_a.material_override = ring_mat
	_ring_b.material_override = ring_mat

	if _light != null:
		_light.light_color = chi_color


func _physics_process(delta: float) -> void:
	if _has_hit:
		return

	_elapsed += delta
	if _elapsed >= max_lifetime:
		_spawn_impact_sparks(global_position, false)
		queue_free()
		return

	global_position += move_direction * speed * delta

	if _visual_root != null:
		var pulse: float = 1.0 + sin(_elapsed * 26.0) * 0.1
		_visual_root.scale = Vector3(pulse, pulse, pulse)
		_visual_root.rotation.y = atan2(-move_direction.z, move_direction.x)
		_visual_root.rotation.x += delta * 9.0
	if _ring_a != null:
		_ring_a.rotation.y += delta * 14.0
	if _ring_b != null:
		_ring_b.rotation.z -= delta * 11.0

	_trail_timer += delta
	if _trail_timer >= 0.04:
		_trail_timer = 0.0
		_spawn_trail_orb()

	# Out of arena bounds check (3D XZ)
	if absf(global_position.x) > 10.5 or absf(global_position.z) > 6.5:
		queue_free()
		return

	# Check hit against target fighter in full 3D
	if target_fighter != null and is_instance_valid(target_fighter):
		if target_fighter.has_method("is_ko") and target_fighter.is_ko():
			return
		if target_fighter.has_method("is_invulnerable") and target_fighter.is_invulnerable():
			return
		var target_center: Vector3 = target_fighter.global_position + Vector3(0.0, 1.0, 0.0)
		var dx: float = global_position.x - target_center.x
		var dz: float = global_position.z - target_center.z
		var dist_xz: float = Vector2(dx, dz).length()
		var dy: float = absf(global_position.y - target_center.y)
		if dist_xz <= hit_radius and dy <= 1.05:
			_has_hit = true
			var hit_pos: Vector3 = (global_position + target_center) * 0.5
			var kb_horiz: float = knockback.x
			var kb := Vector3(move_direction.x * kb_horiz, knockback.y, move_direction.z * kb_horiz)
			if target_fighter.has_method("apply_hit"):
				target_fighter.apply_hit(damage, kb, hitstun, true, owner_fighter, hit_pos)
			_spawn_impact_sparks(hit_pos, true)
			queue_free()


func _spawn_trail_orb() -> void:
	var host: Node = get_parent()
	if host == null:
		return

	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	sphere.radial_segments = 5
	sphere.rings = 2
	orb.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(chi_color.r, chi_color.g, chi_color.b, 0.55)
	orb.material_override = mat

	host.add_child(orb)
	orb.global_position = global_position + Vector3(randf_range(-0.08, 0.08), randf_range(-0.14, 0.14), randf_range(-0.08, 0.08))

	var tween := host.create_tween()
	tween.set_parallel(true)
	tween.tween_property(orb, "scale", Vector3.ONE * 0.05, 0.2)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.2)
	tween.chain().tween_callback(orb.queue_free)


func _spawn_impact_sparks(pos: Vector3, large: bool) -> void:
	var host: Node = get_parent()
	if host == null:
		return

	var root := Node3D.new()
	host.add_child(root)
	root.global_position = pos

	var count: int = 16 if large else 8
	var tween := host.create_tween()
	tween.set_parallel(true)

	# Central flash sphere
	var flash := MeshInstance3D.new()
	var flash_sphere := SphereMesh.new()
	flash_sphere.radius = 0.55 if large else 0.28
	flash_sphere.height = flash_sphere.radius * 2.0
	flash_sphere.radial_segments = 5
	flash_sphere.rings = 2
	flash.mesh = flash_sphere
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.albedo_color = Color(1.0, 0.96, 0.85, 0.95)
	flash.material_override = flash_mat
	root.add_child(flash)
	tween.tween_property(flash, "scale", Vector3.ONE * (2.2 if large else 1.4), 0.22)
	tween.tween_property(flash_mat, "albedo_color:a", 0.0, 0.22)

	for i in range(count):
		var spark := MeshInstance3D.new()
		var s_mesh := SphereMesh.new()
		s_mesh.radius = randf_range(0.06, 0.13)
		s_mesh.height = s_mesh.radius * 2.0
		s_mesh.radial_segments = 5
		s_mesh.rings = 2
		spark.mesh = s_mesh

		var s_mat := StandardMaterial3D.new()
		s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var c: Color = chi_color.lightened(randf_range(0.0, 0.55))
		s_mat.albedo_color = Color(c.r, c.g, c.b, 1.0)
		spark.material_override = s_mat
		root.add_child(spark)

		var angle: float = randf() * TAU
		var z_off: float = randf_range(-0.45, 0.45)
		var dist: float = randf_range(0.8, 2.0) if large else randf_range(0.4, 1.0)
		var target_pos := Vector3(cos(angle) * dist, sin(angle) * dist, z_off)
		var dur: float = randf_range(0.18, 0.34)
		tween.tween_property(spark, "position", target_pos, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(spark, "scale", Vector3.ONE * 0.08, dur)
		tween.tween_property(s_mat, "albedo_color:a", 0.0, dur)

	tween.chain().tween_callback(root.queue_free)
