class_name CombatVFX
extends Node3D

## Procedural stylized cartoon / arcade fighting game particle VFX system.
## Zero external textures, zero GPUParticles3D, zero Tween leaks, 100% headless-safe.

const RUNNER_NAME: String = "CombatVFXRunner"
const AURA_NAME: String = "ChiAuraFX"

static var _textures: Dictionary = {}
static var _spark_vertical_tex: ImageTexture = null
static var _unit_quad: QuadMesh = null
static var _rng: RandomNumberGenerator = null


class ParticleEntry:
	var node: MeshInstance3D = null
	var mat: StandardMaterial3D = null
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var drag: float = 0.0
	var gravity: float = 0.0
	var age: float = 0.0
	var lifetime: float = 0.25
	var start_scale: Vector3 = Vector3.ONE
	var end_scale: Vector3 = Vector3.ONE
	var spin: float = 0.0
	var spin_vel: float = 0.0
	var base_color: Color = Color.WHITE
	var hold_ratio: float = 0.45
	var pop_curve: bool = false
	var align_mode: int = 0  # 0 = billboard, 1 = velocity-aligned spark, 2 = ground flat, 3 = slash arc
	var slash_dir: Vector3 = Vector3.RIGHT
	var base_yaw: float = 0.0


class ChiAuraController:
	extends Node3D

	var flame_particles: CPUParticles3D = null
	var streak_particles: CPUParticles3D = null
	var ground_ring: MeshInstance3D = null
	var ground_ring_mat: StandardMaterial3D = null
	var is_active: bool = false
	var base_tint: Color = Color(1.0, 0.65, 0.15)
	var pulse_time: float = 0.0

	func _enter_tree() -> void:
		if is_active:
			if flame_particles != null:
				flame_particles.emitting = true
			if streak_particles != null:
				streak_particles.emitting = true

	func _process(delta: float) -> void:
		if not is_active:
			return
		pulse_time += delta
		if ground_ring != null and is_instance_valid(ground_ring):
			var s: float = 1.0 + sin(pulse_time * 8.5) * 0.12
			ground_ring.scale = Vector3(s * 1.45, s * 1.45, 1.0)
			ground_ring.rotation.y = pulse_time * 1.4
		if ground_ring_mat != null:
			var a: float = 0.52 + sin(pulse_time * 11.0) * 0.18
			ground_ring_mat.albedo_color = Color(base_tint.r, base_tint.g, base_tint.b, a)


class VFXRunner:
	extends Node3D

	var _entries: Array[ParticleEntry] = []

	func _process(delta: float) -> void:
		if _entries.is_empty():
			return

		var cam: Camera3D = null
		var vp: Viewport = get_viewport()
		if vp != null:
			cam = vp.get_camera_3d()

		var i: int = _entries.size() - 1
		while i >= 0:
			var e: ParticleEntry = _entries[i]
			if e.node == null or not is_instance_valid(e.node):
				_entries.remove_at(i)
				i -= 1
				continue

			e.age += delta
			if e.age >= e.lifetime:
				e.node.queue_free()
				_entries.remove_at(i)
				i -= 1
				continue

			var t: float = clampf(e.age / maxf(e.lifetime, 0.001), 0.0, 1.0)

			# Motion
			if e.drag > 0.0:
				var damp: float = maxf(0.0, 1.0 - e.drag * delta)
				e.vel *= damp
			if e.gravity != 0.0:
				e.vel.y += e.gravity * delta
			e.pos += e.vel * delta
			e.spin += e.spin_vel * delta

			# Scale curve
			var scale_t: float = t
			if e.pop_curve:
				# Snappy cartoon pop: overshoot early, then ease out
				if t < 0.2:
					scale_t = (t / 0.2) * 1.12
				else:
					scale_t = lerpf(1.12, 1.0, (t - 0.2) / 0.8)
			else:
				scale_t = 1.0 - pow(1.0 - t, 2.0)

			var cur_scale: Vector3 = e.start_scale.lerp(e.end_scale, scale_t)

			# Alpha hold for crisp cartoon punch, then clean fade out
			var alpha: float = 1.0
			if t > e.hold_ratio:
				var fade_t: float = (t - e.hold_ratio) / maxf(1.0 - e.hold_ratio, 0.001)
				alpha = clampf(1.0 - fade_t, 0.0, 1.0)

			e.mat.albedo_color = Color(e.base_color.r, e.base_color.g, e.base_color.b, e.base_color.a * alpha)

			_apply_entry_transform(e, cur_scale, cam)
			i -= 1

	func _apply_entry_transform(e: ParticleEntry, cur_scale: Vector3, cam: Camera3D) -> void:
		var n: MeshInstance3D = e.node
		if not is_inside_tree():
			n.position = e.pos
			n.scale = cur_scale
			return

		var safe_scale: Vector3 = Vector3(
			maxf(cur_scale.x, 0.001),
			maxf(cur_scale.y, 0.001),
			maxf(cur_scale.z, 0.001)
		)

		if e.align_mode == 2:
			# Flat ground ring on XZ plane
			var b_flat: Basis = Basis(Vector3.UP, e.base_yaw + e.spin) * Basis(Vector3.RIGHT, -PI * 0.5)
			n.global_transform = Transform3D(b_flat.scaled(safe_scale), e.pos)
			return

		var to_cam: Vector3 = Vector3.BACK
		if cam != null and is_instance_valid(cam):
			var diff: Vector3 = cam.global_position - e.pos
			if diff.length_squared() > 0.0001:
				to_cam = diff.normalized()

		if e.align_mode == 1:
			# Velocity-aligned spark facing camera
			var x_axis: Vector3 = e.vel
			if x_axis.length_squared() < 0.0001:
				x_axis = Vector3.RIGHT
			else:
				x_axis = x_axis.normalized()
			var proj: Vector3 = x_axis - to_cam * x_axis.dot(to_cam)
			if proj.length_squared() < 0.0001:
				proj = Vector3.RIGHT - to_cam * Vector3.RIGHT.dot(to_cam)
				if proj.length_squared() < 0.0001:
					proj = Vector3.UP
			x_axis = proj.normalized()
			var y_axis: Vector3 = to_cam.cross(x_axis).normalized()
			var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
			var b_vel: Basis = Basis(x_axis, y_axis, z_axis).scaled(safe_scale)
			n.global_transform = Transform3D(b_vel, e.pos)
			return

		if e.align_mode == 3:
			# Slash arc oriented along slash_dir and tilted slightly toward camera so it never vanishes edge-on
			var x_dir: Vector3 = e.slash_dir
			if x_dir.length_squared() < 0.0001:
				x_dir = Vector3.RIGHT
			else:
				x_dir = x_dir.normalized()
			var proj_x: Vector3 = x_dir - to_cam * x_dir.dot(to_cam)
			if proj_x.length_squared() < 0.0001:
				proj_x = Vector3.RIGHT
			else:
				proj_x = proj_x.normalized()
			var y_dir: Vector3 = to_cam.cross(proj_x).normalized()
			var z_dir: Vector3 = proj_x.cross(y_dir).normalized()
			var tilt: Basis = Basis(proj_x, 0.22)
			var b_slash: Basis = (tilt * Basis(proj_x, y_dir, z_dir)).scaled(safe_scale)
			n.global_transform = Transform3D(b_slash, e.pos)
			return

		# Default: camera-facing billboard with Z spin
		var up_ref: Vector3 = Vector3.UP
		if absf(to_cam.dot(up_ref)) > 0.98:
			up_ref = Vector3.RIGHT
		var right_axis: Vector3 = up_ref.cross(to_cam).normalized()
		var up_axis: Vector3 = to_cam.cross(right_axis).normalized()
		var bb: Basis = Basis(right_axis, up_axis, to_cam)
		bb = bb * Basis(Vector3.BACK, e.spin)
		n.global_transform = Transform3D(bb.scaled(safe_scale), e.pos)

	func spawn_quad(
		tex: ImageTexture,
		world_pos: Vector3,
		vel: Vector3,
		drag: float,
		gravity: float,
		lifetime: float,
		start_scale: Vector3,
		end_scale: Vector3,
		spin: float,
		spin_vel: float,
		color: Color,
		hold_ratio: float,
		pop_curve: bool,
		align_mode: int,
		blend_mode: int,
		no_depth_test: bool,
		render_priority: int,
		quad_mesh: QuadMesh
	) -> ParticleEntry:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = quad_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.blend_mode = blend_mode as BaseMaterial3D.BlendMode
		mat.no_depth_test = no_depth_test
		mat.render_priority = render_priority
		mat.albedo_texture = tex
		mat.albedo_color = color
		mi.material_override = mat

		add_child(mi)

		var entry: ParticleEntry = ParticleEntry.new()
		entry.node = mi
		entry.mat = mat
		entry.pos = world_pos
		entry.vel = vel
		entry.drag = drag
		entry.gravity = gravity
		entry.lifetime = maxf(lifetime, 0.04)
		entry.start_scale = start_scale
		entry.end_scale = end_scale
		entry.spin = spin
		entry.spin_vel = spin_vel
		entry.base_color = color
		entry.hold_ratio = clampf(hold_ratio, 0.05, 0.95)
		entry.pop_curve = pop_curve
		entry.align_mode = align_mode

		var cam: Camera3D = null
		var vp: Viewport = get_viewport()
		if vp != null:
			cam = vp.get_camera_3d()
		_apply_entry_transform(entry, start_scale, cam)
		_entries.append(entry)
		return entry


# ---------------------------------------------------------------------------
# Public Static API
# ---------------------------------------------------------------------------

static func get_or_attach_runner(parent: Node) -> VFXRunner:
	if parent == null or not is_instance_valid(parent):
		return null
	var existing: Node = parent.get_node_or_null(RUNNER_NAME)
	if existing is VFXRunner:
		return existing as VFXRunner
	var runner: VFXRunner = VFXRunner.new()
	runner.name = RUNNER_NAME
	parent.add_child(runner)
	return runner


static func spawn_hit_spark(
	parent: Node,
	world_pos: Vector3,
	heavy: bool = false,
	facing: float = 1.0,
	tint: Color = Color(1.0, 0.82, 0.2)
) -> void:
	var runner: VFXRunner = get_or_attach_runner(parent)
	if runner == null:
		return
	var r: RandomNumberGenerator = _get_rng()
	var quad: QuadMesh = _get_unit_quad()
	var dir_sign: float = 1.0 if facing >= 0.0 else -1.0

	# 1. Comic jagged starburst (no_depth_test = true, BLEND_MODE_MIX)
	var star_scale: float = 1.85 if heavy else 1.25
	var star_tint: Color = tint.lerp(Color.WHITE, 0.28)
	star_tint.a = 1.0
	runner.spawn_quad(
		_get_texture("starburst"),
		world_pos,
		Vector3.ZERO,
		0.0,
		0.0,
		0.14 if heavy else 0.10,
		Vector3(star_scale * 0.45, star_scale * 0.45, 1.0),
		Vector3(star_scale, star_scale, 1.0),
		r.randf_range(-0.35, 0.35),
		dir_sign * r.randf_range(1.2, 2.6),
		star_tint,
		0.55,
		true,
		0,
		BaseMaterial3D.BLEND_MODE_MIX,
		true,
		12,
		quad
	)

	# 2. Spinning manga speed lines (BLEND_MODE_ADD)
	var line_scale: float = 2.45 if heavy else 1.55
	var line_color: Color = Color(tint.r, tint.g, tint.b, 0.95)
	runner.spawn_quad(
		_get_texture("speed_lines"),
		world_pos,
		Vector3.ZERO,
		0.0,
		0.0,
		0.18 if heavy else 0.13,
		Vector3(line_scale * 0.35, line_scale * 0.35, 1.0),
		Vector3(line_scale, line_scale, 1.0),
		r.randf_range(0.0, TAU),
		dir_sign * (8.5 if heavy else 6.0),
		line_color,
		0.35,
		false,
		0,
		BaseMaterial3D.BLEND_MODE_ADD,
		true,
		11,
		quad
	)

	# 3. Flying velocity-aligned cartoon sparks
	var spark_tex: ImageTexture = _get_texture("spark_diamond")
	var spark_count: int = 16 if heavy else 8
	for idx in range(spark_count):
		var angle: float = (float(idx) / float(spark_count)) * TAU + r.randf_range(-0.22, 0.22)
		var elev: float = r.randf_range(-0.55, 0.72)
		var speed: float = r.randf_range(5.5, 11.5) if heavy else r.randf_range(3.8, 7.8)
		var vel: Vector3 = Vector3(
			cos(angle) * speed + dir_sign * r.randf_range(0.6, 2.0),
			elev * speed + (1.2 if heavy else 0.6),
			sin(angle) * speed * 0.45
		)
		var s_len: float = r.randf_range(0.65, 1.15) if heavy else r.randf_range(0.42, 0.75)
		var s_wid: float = s_len * r.randf_range(0.32, 0.46)
		var spark_color: Color = Color.WHITE.lerp(tint, r.randf_range(0.25, 0.85))
		spark_color.a = 1.0
		runner.spawn_quad(
			spark_tex,
			world_pos + vel.normalized() * 0.08,
			vel,
			6.5,
			-9.5,
			r.randf_range(0.16, 0.28) if heavy else r.randf_range(0.12, 0.21),
			Vector3(s_len, s_wid, 1.0),
			Vector3(s_len * 0.35, s_wid * 0.25, 1.0),
			0.0,
			0.0,
			spark_color,
			0.55,
			false,
			1,
			BaseMaterial3D.BLEND_MODE_ADD,
			true,
			13,
			quad
		)

	# 4. Heavy hit expanding parry ring
	if heavy:
		var ring_color: Color = Color(tint.r, tint.g, tint.b, 0.95)
		runner.spawn_quad(
			_get_texture("parry_ring"),
			world_pos,
			Vector3.ZERO,
			0.0,
			0.0,
			0.24,
			Vector3(0.45, 0.45, 1.0),
			Vector3(2.8, 2.8, 1.0),
			r.randf_range(0.0, TAU),
			dir_sign * 2.5,
			ring_color,
			0.35,
			false,
			0,
			BaseMaterial3D.BLEND_MODE_ADD,
			true,
			10,
			quad
		)


static func spawn_swing_arc(
	parent: Node,
	world_pos: Vector3,
	dir_vec: Vector3,
	heavy: bool = false,
	tint: Color = Color(1.0, 0.92, 0.7)
) -> void:
	var runner: VFXRunner = get_or_attach_runner(parent)
	if runner == null:
		return
	var r: RandomNumberGenerator = _get_rng()
	var quad: QuadMesh = _get_unit_quad()
	var sdir: Vector3 = dir_vec.normalized() if dir_vec.length_squared() > 0.0001 else Vector3.RIGHT

	var arc_size: float = 1.65 if heavy else 1.2
	var arc_color: Color = Color(tint.r, tint.g, tint.b, 0.95)
	var e: ParticleEntry = runner.spawn_quad(
		_get_texture("crescent_arc"),
		world_pos + sdir * 0.15,
		sdir * (1.8 if heavy else 1.2),
		5.0,
		0.0,
		0.15 if heavy else 0.11,
		Vector3(arc_size * 0.65, arc_size * 0.55, 1.0),
		Vector3(arc_size * 1.15, arc_size * 1.05, 1.0),
		0.0,
		0.0,
		arc_color,
		0.45,
		true,
		3,
		BaseMaterial3D.BLEND_MODE_ADD,
		false,
		8,
		quad
	)
	if e != null:
		e.slash_dir = sdir

	# 3 trailing whoosh streaks
	var spark_tex: ImageTexture = _get_texture("spark_diamond")
	var up_hint: Vector3 = Vector3.UP if absf(sdir.dot(Vector3.UP)) < 0.9 else Vector3.BACK
	var perp: Vector3 = sdir.cross(up_hint).normalized()
	for idx in range(3):
		var offset_mag: float = (float(idx) - 1.0) * (0.28 if heavy else 0.2)
		var start_p: Vector3 = world_pos - sdir * (0.1 + float(idx) * 0.08) + perp * offset_mag
		var vel: Vector3 = sdir * r.randf_range(4.5, 7.0) + perp * (offset_mag * 2.0)
		var len_s: float = r.randf_range(0.55, 0.95) if heavy else r.randf_range(0.4, 0.68)
		var streak_color: Color = Color.WHITE.lerp(tint, 0.55)
		streak_color.a = 0.92
		runner.spawn_quad(
			spark_tex,
			start_p,
			vel,
			6.0,
			0.0,
			r.randf_range(0.11, 0.16),
			Vector3(len_s, 0.22 if heavy else 0.16, 1.0),
			Vector3(len_s * 0.3, 0.06, 1.0),
			0.0,
			0.0,
			streak_color,
			0.5,
			false,
			1,
			BaseMaterial3D.BLEND_MODE_ADD,
			false,
			7,
			quad
		)


static func spawn_block_sparks(
	parent: Node,
	world_pos: Vector3,
	incoming_normal: Vector3,
	perfect_parry: bool = false
) -> void:
	var runner: VFXRunner = get_or_attach_runner(parent)
	if runner == null:
		return
	var r: RandomNumberGenerator = _get_rng()
	var quad: QuadMesh = _get_unit_quad()
	var nrm: Vector3 = incoming_normal.normalized() if incoming_normal.length_squared() > 0.0001 else Vector3.RIGHT

	var main_tint: Color = Color(1.0, 0.88, 0.2) if perfect_parry else Color(0.3, 0.86, 1.0)
	var accent_tint: Color = Color(1.0, 0.55, 0.1) if perfect_parry else Color(0.65, 0.96, 1.0)
	var ring_tex: ImageTexture = _get_texture("parry_ring")

	# Primary ring
	runner.spawn_quad(
		ring_tex,
		world_pos,
		Vector3.ZERO,
		0.0,
		0.0,
		0.28 if perfect_parry else 0.18,
		Vector3(0.32, 0.32, 1.0),
		Vector3(2.4 if perfect_parry else 1.5, 2.4 if perfect_parry else 1.5, 1.0),
		r.randf_range(0.0, TAU),
		3.5 if perfect_parry else 1.5,
		main_tint,
		0.42,
		true,
		0,
		BaseMaterial3D.BLEND_MODE_ADD,
		true,
		12,
		quad
	)

	# Secondary outer gold ring on perfect parry
	if perfect_parry:
		runner.spawn_quad(
			ring_tex,
			world_pos,
			Vector3.ZERO,
			0.0,
			0.0,
			0.34,
			Vector3(0.55, 0.55, 1.0),
			Vector3(3.15, 3.15, 1.0),
			r.randf_range(0.0, TAU),
			-4.0,
			accent_tint,
			0.3,
			false,
			0,
			BaseMaterial3D.BLEND_MODE_ADD,
			true,
			11,
			quad
		)
		runner.spawn_quad(
			_get_texture("starburst"),
			world_pos,
			Vector3.ZERO,
			0.0,
			0.0,
			0.14,
			Vector3(0.55, 0.55, 1.0),
			Vector3(1.55, 1.55, 1.0),
			r.randf_range(-0.3, 0.3),
			2.0,
			Color(1.0, 0.96, 0.72, 1.0),
			0.5,
			true,
			0,
			BaseMaterial3D.BLEND_MODE_ADD,
			true,
			13,
			quad
		)

	# Directional deflection sparks along incoming_normal
	var spark_tex: ImageTexture = _get_texture("spark_diamond")
	var up_ref: Vector3 = Vector3.UP if absf(nrm.dot(Vector3.UP)) < 0.9 else Vector3.BACK
	var tangent_a: Vector3 = nrm.cross(up_ref).normalized()
	var tangent_b: Vector3 = nrm.cross(tangent_a).normalized()
	var spark_count: int = 14 if perfect_parry else 8
	for _idx in range(spark_count):
		var spread_a: float = r.randf_range(-0.85, 0.85)
		var spread_b: float = r.randf_range(-0.65, 0.65)
		var dir: Vector3 = (nrm * r.randf_range(0.55, 1.15) + tangent_a * spread_a + tangent_b * spread_b).normalized()
		var spd: float = r.randf_range(5.5, 11.0) if perfect_parry else r.randf_range(4.0, 8.2)
		var s_len: float = r.randf_range(0.55, 0.95) if perfect_parry else r.randf_range(0.38, 0.68)
		var c: Color = Color.WHITE.lerp(main_tint if r.randf() < 0.7 else accent_tint, r.randf_range(0.3, 0.85))
		c.a = 1.0
		runner.spawn_quad(
			spark_tex,
			world_pos + dir * 0.06,
			dir * spd,
			6.0,
			-8.5,
			r.randf_range(0.16, 0.28) if perfect_parry else r.randf_range(0.12, 0.21),
			Vector3(s_len, s_len * 0.34, 1.0),
			Vector3(s_len * 0.28, s_len * 0.12, 1.0),
			0.0,
			0.0,
			c,
			0.5,
			false,
			1,
			BaseMaterial3D.BLEND_MODE_ADD,
			true,
			13,
			quad
		)


static func set_chi_aura(
	fighter: Node3D,
	active: bool,
	tint: Color = Color(1.0, 0.65, 0.15)
) -> void:
	if fighter == null or not is_instance_valid(fighter):
		return

	var aura: ChiAuraController = fighter.get_node_or_null(AURA_NAME) as ChiAuraController
	if aura == null:
		if not active:
			return
		aura = _create_chi_aura(tint)
		fighter.add_child(aura)

	aura.base_tint = tint
	aura.is_active = active

	var in_tree: bool = fighter.is_inside_tree()
	if aura.flame_particles != null:
		aura.flame_particles.emitting = active and in_tree
		var f_mat: StandardMaterial3D = aura.flame_particles.material_override as StandardMaterial3D
		if f_mat != null:
			f_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.95)
	if aura.streak_particles != null:
		aura.streak_particles.emitting = active and in_tree
		var s_mat: StandardMaterial3D = aura.streak_particles.material_override as StandardMaterial3D
		if s_mat != null:
			s_mat.albedo_color = Color.WHITE.lerp(tint, 0.45)
	if aura.ground_ring != null:
		aura.ground_ring.visible = active
	if aura.ground_ring_mat != null:
		aura.ground_ring_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.58)


static func spawn_chi_burst(
	parent: Node,
	foot_pos: Vector3,
	tint: Color = Color(1.0, 0.72, 0.2)
) -> void:
	var runner: VFXRunner = get_or_attach_runner(parent)
	if runner == null:
		return
	var r: RandomNumberGenerator = _get_rng()
	var quad: QuadMesh = _get_unit_quad()

	# 1. Expanding ground shockwave ring
	runner.spawn_quad(
		_get_texture("parry_ring"),
		foot_pos + Vector3(0.0, 0.04, 0.0),
		Vector3.ZERO,
		0.0,
		0.0,
		0.36,
		Vector3(0.55, 0.55, 1.0),
		Vector3(4.2, 4.2, 1.0),
		0.0,
		3.8,
		Color(tint.r, tint.g, tint.b, 1.0),
		0.35,
		false,
		2,
		BaseMaterial3D.BLEND_MODE_ADD,
		false,
		9,
		quad
	)

	# 2. Vertical speed-lines flash
	runner.spawn_quad(
		_get_texture("speed_lines"),
		foot_pos + Vector3(0.0, 0.95, 0.0),
		Vector3.UP * 0.6,
		2.0,
		0.0,
		0.24,
		Vector3(0.9, 0.9, 1.0),
		Vector3(3.4, 3.4, 1.0),
		r.randf_range(0.0, TAU),
		6.0,
		Color(tint.r, tint.g, tint.b, 0.95),
		0.35,
		false,
		0,
		BaseMaterial3D.BLEND_MODE_ADD,
		false,
		10,
		quad
	)

	# 3. 14 rising stylized flame_wisp bursts
	var flame_tex: ImageTexture = _get_texture("flame_wisp")
	for idx in range(14):
		var angle: float = (float(idx) / 14.0) * TAU + r.randf_range(-0.18, 0.18)
		var rad: float = r.randf_range(0.22, 0.72)
		var spawn_p: Vector3 = foot_pos + Vector3(cos(angle) * rad, r.randf_range(0.1, 0.45), sin(angle) * rad)
		var vel: Vector3 = Vector3(cos(angle) * r.randf_range(1.2, 2.8), r.randf_range(3.6, 6.8), sin(angle) * r.randf_range(1.2, 2.8))
		var w: float = r.randf_range(0.45, 0.78)
		var h: float = w * r.randf_range(1.85, 2.35)
		var fc: Color = Color.WHITE.lerp(tint, r.randf_range(0.35, 0.95))
		fc.a = 0.98
		runner.spawn_quad(
			flame_tex,
			spawn_p,
			vel,
			2.4,
			0.8,
			r.randf_range(0.3, 0.46),
			Vector3(w * 0.7, h * 0.65, 1.0),
			Vector3(w * 1.15, h * 1.35, 1.0),
			r.randf_range(-0.2, 0.2),
			r.randf_range(-1.2, 1.2),
			fc,
			0.45,
			true,
			0,
			BaseMaterial3D.BLEND_MODE_ADD,
			false,
			10,
			quad
		)

	# 4. Radial cartoon dust puffs
	spawn_dust_puff(parent, foot_pos + Vector3(0.0, 0.08, 0.0), Vector3.ZERO, 8, 1.25)


static func spawn_dust_puff(
	parent: Node,
	ground_pos: Vector3,
	dir_vec: Vector3 = Vector3.ZERO,
	count: int = 5,
	scale_mult: float = 1.0
) -> void:
	var runner: VFXRunner = get_or_attach_runner(parent)
	if runner == null or count <= 0:
		return
	var r: RandomNumberGenerator = _get_rng()
	var quad: QuadMesh = _get_unit_quad()
	var dust_tex: ImageTexture = _get_texture("dust_puff")
	var has_dir: bool = dir_vec.length_squared() > 0.0001
	var base_dir: Vector3 = dir_vec.normalized() if has_dir else Vector3.ZERO

	for idx in range(count):
		var angle: float = (float(idx) / float(max(count, 1))) * TAU + r.randf_range(-0.35, 0.35)
		var radial: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var vel: Vector3
		if has_dir:
			vel = base_dir * r.randf_range(1.6, 3.4) + radial * r.randf_range(0.4, 1.2)
		else:
			vel = radial * r.randf_range(1.6, 3.6)
		vel.y = r.randf_range(0.55, 1.65)

		var start_p: Vector3 = ground_pos + radial * (0.14 * scale_mult) + Vector3(0.0, 0.12 * scale_mult, 0.0)
		var s: float = r.randf_range(0.42, 0.68) * scale_mult
		var shade: float = r.randf_range(0.9, 1.0)
		var dust_color: Color = Color(shade, shade * 0.96, shade * 0.88, 0.96)
		runner.spawn_quad(
			dust_tex,
			start_p,
			vel,
			4.6,
			-0.8,
			r.randf_range(0.32, 0.52),
			Vector3(s * 0.55, s * 0.55, 1.0),
			Vector3(s * 1.45, s * 1.45, 1.0),
			r.randf_range(0.0, TAU),
			r.randf_range(-2.2, 2.2),
			dust_color,
			0.45,
			true,
			0,
			BaseMaterial3D.BLEND_MODE_MIX,
			false,
			4,
			quad
		)


# ---------------------------------------------------------------------------
# Internal Helpers
# ---------------------------------------------------------------------------

static func _create_chi_aura(tint: Color) -> ChiAuraController:
	var aura: ChiAuraController = ChiAuraController.new()
	aura.name = AURA_NAME
	aura.base_tint = tint

	# Rising cartoon flame wisps
	var flame: CPUParticles3D = CPUParticles3D.new()
	flame.name = "FlameWisps"
	flame.emitting = false
	flame.amount = 18
	flame.lifetime = 0.55
	flame.preprocess = 0.0
	flame.randomness = 0.35
	flame.local_coords = false
	flame.mesh = _get_unit_quad()
	flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	flame.emission_ring_axis = Vector3.UP
	flame.emission_ring_height = 0.4
	flame.emission_ring_radius = 0.48
	flame.emission_ring_inner_radius = 0.18
	flame.direction = Vector3.UP
	flame.spread = 14.0
	flame.initial_velocity_min = 2.0
	flame.initial_velocity_max = 3.6
	flame.gravity = Vector3(0.0, 1.4, 0.0)
	flame.scale_amount_min = 0.45
	flame.scale_amount_max = 0.85

	var flame_curve: Curve = Curve.new()
	flame_curve.add_point(Vector2(0.0, 0.6))
	flame_curve.add_point(Vector2(0.25, 1.15))
	flame_curve.add_point(Vector2(1.0, 0.05))
	flame.scale_amount_curve = flame_curve

	var flame_grad: Gradient = Gradient.new()
	flame_grad.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	flame_grad.set_color(1, Color(1.0, 0.75, 0.4, 0.0))
	flame_grad.add_point(0.18, Color(1.0, 1.0, 1.0, 0.95))
	flame_grad.add_point(0.65, Color(1.0, 0.92, 0.85, 0.85))
	flame.color_ramp = flame_grad

	var f_mat: StandardMaterial3D = StandardMaterial3D.new()
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	f_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	f_mat.vertex_color_use_as_albedo = true
	f_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	f_mat.albedo_texture = _get_texture("flame_wisp")
	f_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.95)
	flame.material_override = f_mat
	flame.position = Vector3(0.0, 0.35, 0.0)
	aura.add_child(flame)
	aura.flame_particles = flame

	# Upward spark diamond speed-streaks
	var streaks: CPUParticles3D = CPUParticles3D.new()
	streaks.name = "SpeedStreaks"
	streaks.emitting = false
	streaks.amount = 14
	streaks.lifetime = 0.38
	streaks.randomness = 0.4
	streaks.local_coords = false
	streaks.mesh = _get_unit_quad()
	streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	streaks.emission_ring_axis = Vector3.UP
	streaks.emission_ring_height = 0.65
	streaks.emission_ring_radius = 0.56
	streaks.emission_ring_inner_radius = 0.25
	streaks.direction = Vector3.UP
	streaks.spread = 8.0
	streaks.initial_velocity_min = 4.2
	streaks.initial_velocity_max = 6.8
	streaks.gravity = Vector3.ZERO
	streaks.scale_amount_min = 0.25
	streaks.scale_amount_max = 0.48
	streaks.particle_flag_align_y = true

	var streak_grad: Gradient = Gradient.new()
	streak_grad.set_color(0, Color(1.0, 1.0, 1.0, 0.95))
	streak_grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	streak_grad.add_point(0.55, Color(1.0, 1.0, 1.0, 0.85))
	streaks.color_ramp = streak_grad

	var s_mat: StandardMaterial3D = StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	s_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	s_mat.vertex_color_use_as_albedo = true
	s_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _spark_vertical_tex == null:
		var v_img: Image = _get_texture("spark_diamond").get_image().duplicate() as Image
		v_img.rotate_90(COUNTERCLOCKWISE)
		_spark_vertical_tex = ImageTexture.create_from_image(v_img)
	s_mat.albedo_texture = _spark_vertical_tex
	s_mat.albedo_color = Color.WHITE.lerp(tint, 0.45)
	streaks.material_override = s_mat
	streaks.position = Vector3(0.0, 0.25, 0.0)
	aura.add_child(streaks)
	aura.streak_particles = streaks

	# Subtle pulsing flat ground ring at y = 0.03
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.name = "GroundRing"
	ring.mesh = _get_unit_quad()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	ring.position = Vector3(0.0, 0.03, 0.0)
	ring.scale = Vector3(1.45, 1.45, 1.0)
	ring.visible = false

	var r_mat: StandardMaterial3D = StandardMaterial3D.new()
	r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	r_mat.albedo_texture = _get_texture("parry_ring")
	r_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.58)
	ring.material_override = r_mat
	aura.add_child(ring)
	aura.ground_ring = ring
	aura.ground_ring_mat = r_mat

	return aura


static func _get_unit_quad() -> QuadMesh:
	if _unit_quad == null:
		_unit_quad = QuadMesh.new()
		_unit_quad.size = Vector2.ONE
	return _unit_quad


static func _get_rng() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng


static func _get_texture(key: String) -> ImageTexture:
	if _textures.has(key):
		return _textures[key] as ImageTexture

	var tex: ImageTexture
	match key:
		"starburst":
			tex = _gen_starburst()
		"speed_lines":
			tex = _gen_speed_lines()
		"spark_diamond":
			tex = _gen_spark_diamond()
		"crescent_arc":
			tex = _gen_crescent_arc()
		"parry_ring":
			tex = _gen_parry_ring()
		"flame_wisp":
			tex = _gen_flame_wisp()
		"dust_puff":
			tex = _gen_dust_puff()
		_:
			tex = _gen_spark_diamond()

	_textures[key] = tex
	return tex


# ---------------------------------------------------------------------------
# Procedural Cartoon Texture Generators (Cached Once)
# ---------------------------------------------------------------------------

static func _gen_starburst() -> ImageTexture:
	# 128x128 jagged comic impact flash: pure white core, vibrant yellow-orange mid, bold dark ink-red outline
	var w: int = 128
	var h: int = 128
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var num_spikes: int = 12

	var col_core: Color = Color(1.0, 1.0, 1.0, 1.0)
	var col_mid: Color = Color(1.0, 0.72, 0.12, 1.0)
	var col_outline: Color = Color(0.36, 0.04, 0.04, 1.0)
	var col_clear: Color = Color(0.0, 0.0, 0.0, 0.0)

	for y in range(h):
		for x in range(w):
			var dx: float = (float(x) - cx) / cx
			var dy: float = (float(y) - cy) / cy
			var r: float = sqrt(dx * dx + dy * dy)
			var ang: float = atan2(dy, dx)
			if ang < 0.0:
				ang += TAU

			var seg: float = ang / (TAU / float(num_spikes))
			var spike_idx: int = int(floor(seg))
			var frac: float = seg - float(spike_idx)
			# Sharp triangular spike profile
			var tri: float = 1.0 - absf(frac * 2.0 - 1.0)
			tri = pow(tri, 1.65)
			var is_long: bool = (spike_idx % 2) == 0
			var outer_tip: float = 0.96 if is_long else 0.74
			var inner_valley: float = 0.36
			var edge_r: float = lerpf(inner_valley, outer_tip, tri)

			var c: Color = col_clear
			if r <= edge_r:
				if r > edge_r - 0.075:
					c = col_outline
				elif r > edge_r * 0.56:
					c = col_mid
				else:
					c = col_core
			img.set_pixel(x, y, c)

	return ImageTexture.create_from_image(img)


static func _gen_speed_lines() -> ImageTexture:
	# 128x128 radial tapered manga/comic speed-line wedges radiating from 0.36 < r < 0.98
	var w: int = 128
	var h: int = 128
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var num_wedges: int = 18

	var col_clear: Color = Color(0.0, 0.0, 0.0, 0.0)
	for y in range(h):
		for x in range(w):
			var dx: float = (float(x) - cx) / cx
			var dy: float = (float(y) - cy) / cy
			var r: float = sqrt(dx * dx + dy * dy)
			if r <= 0.36 or r >= 0.98:
				img.set_pixel(x, y, col_clear)
				continue

			var ang: float = atan2(dy, dx)
			if ang < 0.0:
				ang += TAU
			var seg: float = ang / (TAU / float(num_wedges))
			var idx: int = int(floor(seg))
			var dist_center: float = absf((seg - float(idx)) - 0.5)

			var r_norm: float = (r - 0.36) / (0.98 - 0.36)
			var is_major: bool = (idx % 3) == 0
			var r_start: float = 0.0 if is_major else (0.14 if (idx % 2) == 0 else 0.08)
			if r_norm < r_start:
				img.set_pixel(x, y, col_clear)
				continue

			# Taper to sharp point at both inner and outer ends
			var local_t: float = (r_norm - r_start) / maxf(1.0 - r_start, 0.01)
			var width_env: float = sin(local_t * PI)
			var half_width: float = (0.18 if is_major else 0.11) * width_env
			if dist_center <= half_width:
				var alpha: float = 1.0 if dist_center <= half_width * 0.65 else 0.72
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
			else:
				img.set_pixel(x, y, col_clear)

	return ImageTexture.create_from_image(img)


static func _gen_spark_diamond() -> ImageTexture:
	# 64x32 sharp stretched cartoon spark/teardrop with bright white core & saturated rim
	var w: int = 64
	var h: int = 32
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5

	var col_core: Color = Color(1.0, 1.0, 1.0, 1.0)
	var col_rim: Color = Color(1.0, 0.85, 0.62, 1.0)
	var col_clear: Color = Color(0.0, 0.0, 0.0, 0.0)

	for y in range(h):
		for x in range(w):
			var nx: float = (float(x) - cx) / cx
			var ny: float = (float(y) - cy) / cy
			# Slightly teardrop-biased along +X (front slightly wider than trailing tail)
			var x_shaped: float = absf(nx)
			var taper: float = pow(maxf(0.0, 1.0 - x_shaped), 1.35)
			if nx > 0.0:
				taper = pow(maxf(0.0, 1.0 - nx), 0.95)
			var d: float = absf(ny) / maxf(taper, 0.001)
			if d <= 0.92 and x_shaped <= 0.98:
				if d <= 0.48:
					img.set_pixel(x, y, col_core)
				else:
					img.set_pixel(x, y, col_rim)
			else:
				img.set_pixel(x, y, col_clear)

	return ImageTexture.create_from_image(img)


static func _gen_crescent_arc() -> ImageTexture:
	# 128x128 crisp anime/cartoon crescent motion slash arc (difference of two offset circles)
	var w: int = 128
	var h: int = 128
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5

	var col_inner: Color = Color(1.0, 1.0, 1.0, 1.0)
	var col_trail: Color = Color(1.0, 0.88, 0.72, 0.92)
	var col_clear: Color = Color(0.0, 0.0, 0.0, 0.0)

	for y in range(h):
		for x in range(w):
			var dx: float = (float(x) - cx) / cx
			var dy: float = (float(y) - cy) / cy
			# Outer circle centered at (-0.12, 0.0), inner cutout shifted left to (-0.36, 0.0)
			var d_outer: float = sqrt((dx + 0.12) * (dx + 0.12) + dy * dy)
			var d_inner: float = sqrt((dx + 0.36) * (dx + 0.36) + dy * dy * 1.04)

			if d_outer <= 0.92 and d_inner >= 0.72:
				if d_outer >= 0.81:
					img.set_pixel(x, y, col_inner)
				else:
					img.set_pixel(x, y, col_trail)
			else:
				img.set_pixel(x, y, col_clear)

	return ImageTexture.create_from_image(img)


static func _gen_parry_ring() -> ImageTexture:
	# 128x128 crisp concentric comic impact/parry ring with 6 radial accent ticks
	var w: int = 128
	var h: int = 128
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var num_ticks: int = 6

	var col_core: Color = Color(1.0, 1.0, 1.0, 1.0)
	var col_band: Color = Color(0.95, 0.95, 0.95, 0.88)
	var col_clear: Color = Color(0.0, 0.0, 0.0, 0.0)

	for y in range(h):
		for x in range(w):
			var dx: float = (float(x) - cx) / cx
			var dy: float = (float(y) - cy) / cy
			var r: float = sqrt(dx * dx + dy * dy)
			var ang: float = atan2(dy, dx)
			if ang < 0.0:
				ang += TAU

			var seg: float = ang / (TAU / float(num_ticks))
			var dist_tick: float = absf((seg - float(int(floor(seg)))) - 0.5)

			var c: Color = col_clear
			# Crisp outer ring
			if r >= 0.64 and r <= 0.80:
				c = col_core if (r >= 0.68 and r <= 0.76) else col_band
			# Inner thin accent ring
			elif r >= 0.44 and r <= 0.50:
				c = col_band
			# 6 radial accent ticks
			elif r > 0.80 and r <= 0.96 and dist_tick <= 0.06:
				c = col_core
			img.set_pixel(x, y, c)

	return ImageTexture.create_from_image(img)


static func _gen_flame_wisp() -> ImageTexture:
	# 64x128 stylized cartoon cel-shaded flame wisp (white-yellow inner tongue + colored outer tongue)
	var w: int = 64
	var h: int = 128
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5

	var col_inner: Color = Color(1.0, 0.98, 0.82, 1.0)
	var col_outer: Color = Color(1.0, 0.82, 0.55, 0.96)
	var col_clear: Color = Color(0.0, 0.0, 0.0, 0.0)

	for y in range(h):
		# v = 0 at bottom (base of flame), v = 1 at top (tip)
		var v: float = 1.0 - float(y) / float(h - 1)
		# Subtle cartoon wiggle
		var wiggle: float = sin(v * PI * 2.2) * 0.14 * v
		var x_norm: float = 0.0
		var half_w: float = sin(clampf(v, 0.0, 1.0) * PI) * pow(maxf(0.0, 1.0 - v * 0.55), 0.72) * 0.82
		for x in range(w):
			x_norm = ((float(x) - cx) / cx) - wiggle
			var ax: float = absf(x_norm)
			if v >= 0.02 and v <= 0.98 and ax <= half_w:
				# Inner white-yellow tongue sits lower and narrower
				var inner_v: float = v / 0.68
				var inner_w: float = sin(clampf(inner_v, 0.0, 1.0) * PI) * 0.42
				if inner_v >= 0.04 and inner_v <= 0.96 and ax <= inner_w:
					img.set_pixel(x, y, col_inner)
				else:
					img.set_pixel(x, y, col_outer)
			else:
				img.set_pixel(x, y, col_clear)

	return ImageTexture.create_from_image(img)


static func _gen_dust_puff() -> ImageTexture:
	# 128x128 chunky 4-lobe cartoon smoke cloud with dark comic outline and 2-tone cel shading
	var w: int = 128
	var h: int = 128
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5

	var lobes: Array[Vector3] = [
		Vector3(-0.26, 0.06, 0.44),
		Vector3(0.24, 0.10, 0.42),
		Vector3(-0.04, -0.22, 0.48),
		Vector3(0.06, 0.22, 0.38)
	]

	var col_outline: Color = Color(0.22, 0.18, 0.16, 1.0)
	var col_lit: Color = Color(0.98, 0.95, 0.88, 1.0)
	var col_shadow: Color = Color(0.76, 0.70, 0.62, 1.0)
	var col_clear: Color = Color(0.0, 0.0, 0.0, 0.0)

	for y in range(h):
		for x in range(w):
			var dx: float = (float(x) - cx) / cx
			var dy: float = (float(y) - cy) / cy

			var min_sd: float = 999.0
			for lobe in lobes:
				var lx: float = dx - lobe.x
				var ly: float = dy - lobe.y
				var sd: float = sqrt(lx * lx + ly * ly) - lobe.z
				if sd < min_sd:
					min_sd = sd

			if min_sd <= 0.0:
				if min_sd >= -0.075:
					img.set_pixel(x, y, col_outline)
				else:
					# 2-tone cel shading: bright cream top-left, warm shadow bottom-right
					var light_term: float = -dx * 0.55 - dy * 0.75
					if light_term >= -0.04:
						img.set_pixel(x, y, col_lit)
					else:
						img.set_pixel(x, y, col_shadow)
			else:
				img.set_pixel(x, y, col_clear)

	return ImageTexture.create_from_image(img)
