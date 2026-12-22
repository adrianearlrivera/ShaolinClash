class_name TempleArena
extends Node3D

## Procedural Low-Poly 3D Shaolin Mountain Sanctuary (Godot 4.6).
## Zero external assets required: crisp flat-shaded low-poly geometry,
## grand double-tiered temple hall, muk yan jong dummies, guardian lions,
## stone toro lanterns, flickering incense braziers with rising smoke,
## ancient pines & sakura trees, drifting blossom petals, and misty peaks.

var _time: float = 0.0

var _lantern_pivots: Array[Node3D] = []
var _lantern_phases: Array[float] = []

var _brazier_lights: Array[OmniLight3D] = []
var _brazier_base_energies: Array[float] = []
var _brazier_embers: Array[MeshInstance3D] = []
var _brazier_phases: Array[float] = []

var _smoke_puffs: Array[MeshInstance3D] = []
var _smoke_origins: Array[Vector3] = []
var _smoke_phases: Array[float] = []

var _petals: Array[MeshInstance3D] = []
var _petal_base_x: Array[float] = []
var _petal_base_y: Array[float] = []
var _petal_base_z: Array[float] = []
var _petal_speeds: Array[float] = []
var _petal_sway_phases: Array[float] = []
var _petal_tumble_speeds: Array[Vector3] = []

var _clouds: Array[Node3D] = []
var _cloud_base_z: Array[float] = []
var _cloud_base_y: Array[float] = []
var _cloud_speeds: Array[float] = []
var _cloud_offsets: Array[float] = []

var _mat_floor_stone: ShaderMaterial
var _mat_stone_main: ShaderMaterial
var _mat_stone_dark: ShaderMaterial
var _mat_stone_light: ShaderMaterial
var _mat_stone_lion: ShaderMaterial
var _mat_crimson: ShaderMaterial
var _mat_vermilion: ShaderMaterial
var _mat_gold: ShaderMaterial
var _mat_wood_dark: ShaderMaterial
var _mat_wood_warm: ShaderMaterial
var _mat_jade_roof: ShaderMaterial
var _mat_jade_accent: ShaderMaterial
var _mat_bronze: ShaderMaterial
var _mat_ember_core: StandardMaterial3D
var _mat_ember_inner: StandardMaterial3D
var _mat_paper_glow: ShaderMaterial
var _mat_toro_glow: ShaderMaterial
var _mat_lantern_paper: ShaderMaterial
var _mat_tassel: ShaderMaterial
var _mat_cord: ShaderMaterial
var _mat_pine_dark: ShaderMaterial
var _mat_pine_mid: ShaderMaterial
var _mat_sakura_main: ShaderMaterial
var _mat_sakura_light: ShaderMaterial
var _mat_trunk: ShaderMaterial
var _mat_smoke: StandardMaterial3D
var _mat_petal_pink: StandardMaterial3D
var _mat_petal_autumn: StandardMaterial3D
var _mat_cloud: StandardMaterial3D
var _mat_sun_disc: StandardMaterial3D
var _mat_snow_cap: ShaderMaterial
var _mat_mountains: Array[ShaderMaterial] = []


func _ready() -> void:
	_build_materials()
	_setup_environment_and_lighting()
	_build_courtyard_floor()
	_build_enclosed_courtyard_walls()
	_build_temple_hall()
	_build_courtyard_props()
	_build_braziers()
	_build_lanterns()
	_build_trees()
	_build_petals()
	_build_mountains_and_clouds()


func _process(delta: float) -> void:
	_time += delta
	_animate_lanterns()
	_animate_braziers()
	_animate_smoke()
	_animate_petals(delta)
	_animate_clouds(delta)


func _make_material(
	albedo: Color,
	roughness: float = 0.78,
	metallic: float = 0.0,
	emission: Color = Color.BLACK,
	emission_energy: float = 0.0,
	transparent: bool = false,
	double_sided: bool = false,
	unshaded: bool = false
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission_energy > 0.0 and not unshaded:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _add_mesh(
	parent: Node,
	mesh: Mesh,
	mat: Material,
	pos: Vector3,
	rot_deg: Vector3 = Vector3.ZERO,
	node_name: String = "",
	cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if not node_name.is_empty():
		mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = cast_shadow
	parent.add_child(mi)
	return mi


func _box_mesh(size: Vector3, sub_w: int = 0, sub_d: int = 0) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	if sub_w > 0:
		m.subdivide_width = sub_w
	if sub_d > 0:
		m.subdivide_depth = sub_d
	return m


func _cylinder_mesh(
	top_radius: float,
	bottom_radius: float,
	height: float,
	radial_segments: int = 8
) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top_radius
	m.bottom_radius = bottom_radius
	m.height = height
	m.radial_segments = radial_segments
	return m


func _prism_mesh(size: Vector3, left_to_right: float = 0.5) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = size
	m.left_to_right = left_to_right
	return m


func _build_materials() -> void:
	_mat_floor_stone = PS1Materials.make_ps1_material(Color(0.46, 0.44, 0.40), "stone", Vector2(8.0, 4.0))
	_mat_stone_main = PS1Materials.make_ps1_material(Color(0.48, 0.46, 0.42), "stone", Vector2(2.0, 1.5))
	_mat_stone_dark = PS1Materials.make_ps1_material(Color(0.30, 0.29, 0.27), "stone", Vector2(2.0, 1.5))
	_mat_stone_light = PS1Materials.make_ps1_material(Color(0.56, 0.53, 0.48), "stone", Vector2(2.0, 1.5))
	_mat_stone_lion = PS1Materials.make_ps1_material(Color(0.52, 0.50, 0.46), "stone", Vector2(1.5, 1.5))

	_mat_crimson = PS1Materials.make_ps1_material(Color(0.43, 0.15, 0.13), "wood", Vector2(1.5, 2.0))
	_mat_vermilion = PS1Materials.make_ps1_material(Color(0.48, 0.18, 0.14), "stone", Vector2(4.0, 2.0))
	_mat_gold = PS1Materials.make_ps1_material(Color(0.62, 0.50, 0.28), "metal", Vector2(1.5, 1.5))
	_mat_wood_dark = PS1Materials.make_ps1_material(Color(0.20, 0.14, 0.10), "wood", Vector2(2.0, 1.5))
	_mat_wood_warm = PS1Materials.make_ps1_material(Color(0.34, 0.23, 0.15), "wood", Vector2(1.5, 2.0))

	_mat_jade_roof = PS1Materials.make_ps1_material(Color(0.20, 0.23, 0.26), "stone", Vector2(6.0, 2.0))
	_mat_jade_accent = PS1Materials.make_ps1_material(Color(0.26, 0.29, 0.33), "stone", Vector2(2.0, 2.0))
	_mat_bronze = PS1Materials.make_ps1_material(Color(0.28, 0.25, 0.20), "metal", Vector2(2.0, 1.5))

	_mat_ember_core = _make_material(
		Color(1.0, 0.46, 0.08, 0.88),
		0.45,
		0.0,
		Color.BLACK,
		0.0,
		true,
		false,
		true
	)
	_mat_ember_inner = _make_material(
		Color(1.0, 0.85, 0.30, 0.94),
		0.30,
		0.0,
		Color.BLACK,
		0.0,
		true,
		false,
		true
	)
	_mat_paper_glow = PS1Materials.make_ps1_material(
		Color(0.98, 0.84, 0.56),
		"cloth",
		Vector2(2.0, 2.0),
		Color(1.0, 0.62, 0.24),
		0.65
	)
	_mat_toro_glow = PS1Materials.make_ps1_material(
		Color(1.0, 0.78, 0.42),
		"cloth",
		Vector2(1.0, 1.0),
		Color(1.0, 0.56, 0.18),
		0.95
	)
	_mat_lantern_paper = PS1Materials.make_ps1_material(
		Color(0.88, 0.18, 0.12),
		"cloth",
		Vector2(1.5, 1.5),
		Color(1.0, 0.30, 0.10),
		0.75
	)
	_mat_tassel = PS1Materials.make_ps1_material(Color(0.76, 0.11, 0.10), "cloth", Vector2(1.0, 1.5))
	_mat_cord = PS1Materials.make_ps1_material(Color(0.15, 0.10, 0.08), "cloth", Vector2(1.0, 2.0))

	_mat_pine_dark = PS1Materials.make_ps1_material(Color(0.14, 0.21, 0.16), "foliage", Vector2(2.0, 2.0))
	_mat_pine_mid = PS1Materials.make_ps1_material(Color(0.20, 0.28, 0.20), "foliage", Vector2(2.0, 2.0))
	_mat_sakura_main = PS1Materials.make_ps1_material(Color(0.70, 0.58, 0.58), "foliage", Vector2(2.0, 2.0))
	_mat_sakura_light = PS1Materials.make_ps1_material(Color(0.78, 0.68, 0.66), "foliage", Vector2(2.0, 2.0))
	_mat_trunk = PS1Materials.make_ps1_material(Color(0.25, 0.17, 0.12), "wood", Vector2(1.5, 2.5))

	_mat_smoke = _make_material(
		Color(0.78, 0.76, 0.71, 0.15),
		0.95,
		0.0,
		Color.BLACK,
		0.0,
		true,
		false,
		true
	)
	_mat_petal_pink = _make_material(
		Color(0.76, 0.66, 0.64, 0.72),
		0.65,
		0.0,
		Color.BLACK,
		0.0,
		true,
		true,
		true
	)
	_mat_petal_autumn = _make_material(
		Color(0.66, 0.42, 0.24, 0.72),
		0.68,
		0.0,
		Color.BLACK,
		0.0,
		true,
		true,
		true
	)
	_mat_cloud = _make_material(
		Color(0.76, 0.60, 0.54, 0.32),
		0.98,
		0.0,
		Color.BLACK,
		0.0,
		true,
		false,
		true
	)
	_mat_sun_disc = _make_material(
		Color(1.0, 0.74, 0.36),
		1.0,
		0.0,
		Color.BLACK,
		0.0,
		false,
		false,
		true
	)
	_mat_snow_cap = PS1Materials.make_ps1_material(Color(0.82, 0.76, 0.74), "stone", Vector2(2.0, 2.0))
	_mat_mountains = [
		PS1Materials.make_ps1_material(Color(0.28, 0.31, 0.36), "stone", Vector2(4.0, 3.0)),
		PS1Materials.make_ps1_material(Color(0.36, 0.39, 0.43), "stone", Vector2(4.0, 3.0)),
		PS1Materials.make_ps1_material(Color(0.46, 0.48, 0.50), "stone", Vector2(4.0, 3.0)),
	]


func _setup_environment_and_lighting() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.42, 0.49, 0.57)
	sky_mat.sky_horizon_color = Color(0.72, 0.69, 0.64)
	sky_mat.sky_curve = 0.22
	sky_mat.ground_bottom_color = Color(0.26, 0.24, 0.22)
	sky_mat.ground_horizon_color = Color(0.55, 0.52, 0.47)
	sky_mat.sun_angle_max = 28.0

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.46, 0.52, 0.58)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = false
	env.ssao_enabled = true
	env.ssao_radius = 0.45
	env.ssao_intensity = 1.25
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.71, 0.68, 0.63)
	env.fog_density = 0.015
	env.fog_sky_affect = 0.40

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.91, 0.78)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.rotation_degrees = Vector3(-30.0, -34.0, 0.0)
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "CoolFillLight"
	fill.light_color = Color(0.56, 0.64, 0.74)
	fill.light_energy = 0.35
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-34.0, 148.0, 0.0)
	add_child(fill)

	# Focused warm overhead arena spotlight pointing down at the fight courtyard
	var arena_spot := SpotLight3D.new()
	arena_spot.name = "ArenaSpotLight"
	arena_spot.position = Vector3(0.0, 8.5, 1.5)
	arena_spot.rotation_degrees = Vector3(-80.0, 0.0, 0.0)
	arena_spot.light_color = Color(1.0, 0.93, 0.84)
	arena_spot.light_energy = 1.6
	arena_spot.spot_range = 15.5
	arena_spot.spot_angle = 40.0
	arena_spot.spot_attenuation = 1.15
	arena_spot.shadow_enabled = true
	add_child(arena_spot)

	# Subtle overcast overhead light pools along the courtyard floor & flanking walls
	for pool_x in [-5.6, 5.6]:
		var side_spot := SpotLight3D.new()
		side_spot.name = "CourtyardPool_%s" % ("Left" if pool_x < 0.0 else "Right")
		side_spot.position = Vector3(pool_x, 6.8, 0.4)
		side_spot.rotation_degrees = Vector3(-76.0, 0.0, 14.0 if pool_x < 0.0 else -14.0)
		side_spot.light_color = Color(1.0, 0.93, 0.84)
		side_spot.light_energy = 0.85
		side_spot.spot_range = 12.5
		side_spot.spot_angle = 44.0
		side_spot.spot_attenuation = 1.25
		side_spot.shadow_enabled = false
		add_child(side_spot)


func _build_enclosed_courtyard_walls() -> void:
	# Encloses left (x = -9.2), right (x = +9.2), and back (z = -5.5) with weathered stone walls,
	# dark recessed archways, and overhead temple lintels while keeping the fight lane
	# (x in [-7.5, 7.5], z in [-2.8, 3.4]) and central temple stair opening completely clear.
	var enclosure := Node3D.new()
	enclosure.name = "EnclosedCourtyardWalls"
	add_child(enclosure)

	var mat_recess := PS1Materials.make_ps1_material(Color(0.08, 0.07, 0.08), "stone", Vector2(2.0, 2.0))
	var mat_wall := PS1Materials.make_ps1_material(Color(0.39, 0.36, 0.33), "stone", Vector2(3.0, 2.0))
	var mat_wall_trim := PS1Materials.make_ps1_material(Color(0.50, 0.45, 0.39), "stone", Vector2(4.0, 1.0))

	# Side walls: left (x = -9.2) and right (x = +9.2), spanning z = -5.9 to z = +5.1
	for side_val in [-1.0, 1.0]:
		var side: float = float(side_val)
		var wall_x: float = side * 9.2
		var side_name: String = "Left" if side < 0.0 else "Right"
		var side_root := Node3D.new()
		side_root.name = "SideCourtyardWall_%s" % side_name
		side_root.position = Vector3(wall_x, 0.0, -0.4)
		enclosure.add_child(side_root)

		# Heavy base plinth & solid outer stone backing wall behind the recesses
		_add_mesh(side_root, _box_mesh(Vector3(0.90, 0.56, 11.2)), _mat_stone_dark, Vector3(side * 0.12, 0.28, 0.0))
		_add_mesh(side_root, _box_mesh(Vector3(0.65, 5.2, 11.2)), _mat_stone_dark, Vector3(side * 0.55, 2.6, 0.0))

		# Upper continuous stone lintel & dark overhanging temple eave
		_add_mesh(side_root, _box_mesh(Vector3(0.95, 1.15, 11.4)), mat_wall, Vector3(0.0, 4.65, 0.0))
		_add_mesh(side_root, _box_mesh(Vector3(1.12, 0.24, 11.6)), mat_wall_trim, Vector3(-side * 0.06, 4.02, 0.0))
		_add_mesh(side_root, _box_mesh(Vector3(1.45, 0.24, 11.8)), _mat_wood_dark, Vector3(-side * 0.22, 5.28, 0.0))
		_add_mesh(side_root, _box_mesh(Vector3(1.70, 0.22, 12.0)), _mat_jade_roof, Vector3(-side * 0.34, 5.52, 0.0), Vector3(0.0, 0.0, side * 16.0))

		# 4 stone pilasters framing 3 dark recessed courtyard archways
		var pier_zs: Array[float] = [-5.0, -1.7, 1.7, 5.0]
		for pz in pier_zs:
			_add_mesh(side_root, _box_mesh(Vector3(0.86, 4.0, 0.96)), mat_wall, Vector3(0.0, 2.0, pz))
			_add_mesh(side_root, _box_mesh(Vector3(0.98, 0.28, 1.12)), mat_wall_trim, Vector3(-side * 0.04, 0.62, pz))
			_add_mesh(side_root, _box_mesh(Vector3(0.98, 0.22, 1.12)), mat_wall_trim, Vector3(-side * 0.04, 3.82, pz))

		var arch_zs: Array[float] = [-3.35, 0.0, 3.35]
		for az in arch_zs:
			# Deep dark recessed archway backing panel
			_add_mesh(
				side_root,
				_box_mesh(Vector3(0.28, 3.6, 2.48)),
				mat_recess,
				Vector3(side * 0.26, 2.2, az),
				Vector3.ZERO,
				"",
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			# Angled stone arch haunches & heavy overhead lintel cap inside each bay
			_add_mesh(side_root, _box_mesh(Vector3(0.76, 0.32, 2.52)), mat_wall_trim, Vector3(0.0, 3.74, az))
			_add_mesh(side_root, _box_mesh(Vector3(0.74, 0.26, 0.72)), mat_wall, Vector3(0.0, 3.42, az - 0.98), Vector3(36.0, 0.0, 0.0))
			_add_mesh(side_root, _box_mesh(Vector3(0.74, 0.26, 0.72)), mat_wall, Vector3(0.0, 3.42, az + 0.98), Vector3(-36.0, 0.0, 0.0))
			# Subtle timber lattice lintel bar across upper arch recess
			_add_mesh(side_root, _box_mesh(Vector3(0.18, 0.14, 2.38)), _mat_wood_dark, Vector3(side * 0.14, 3.12, az))

	# Back courtyard walls at z = -5.5 flanking the central temple staircase opening (x in [-2.6, 2.6])
	for side_val in [-1.0, 1.0]:
		var side: float = float(side_val)
		var back_name: String = "Left" if side < 0.0 else "Right"
		var back_root := Node3D.new()
		back_root.name = "BackCourtyardWall_%s" % back_name
		back_root.position = Vector3(side * 6.0, 0.0, -5.5)
		enclosure.add_child(back_root)

		# Solid backing wall & base plinth (spans |x| from 2.65 to 9.35)
		_add_mesh(back_root, _box_mesh(Vector3(6.8, 0.56, 0.86)), _mat_stone_dark, Vector3(0.0, 0.28, -0.10))
		_add_mesh(back_root, _box_mesh(Vector3(6.8, 4.9, 0.58)), _mat_stone_dark, Vector3(0.0, 2.45, -0.44))

		# Continuous upper lintel, trim, and overhanging eave
		_add_mesh(back_root, _box_mesh(Vector3(7.0, 1.05, 0.92)), mat_wall, Vector3(0.0, 4.42, 0.0))
		_add_mesh(back_root, _box_mesh(Vector3(7.1, 0.22, 1.06)), mat_wall_trim, Vector3(0.0, 3.84, 0.04))
		_add_mesh(back_root, _box_mesh(Vector3(7.2, 0.22, 1.32)), _mat_wood_dark, Vector3(0.0, 5.00, 0.16))
		_add_mesh(back_root, _box_mesh(Vector3(7.35, 0.20, 1.56)), _mat_jade_roof, Vector3(0.0, 5.22, 0.26), Vector3(16.0, 0.0, 0.0))

		# 3 stone pilasters framing 2 dark recessed courtyard archways
		for lx in [-3.0, 0.0, 3.0]:
			_add_mesh(back_root, _box_mesh(Vector3(0.92, 3.85, 0.82)), mat_wall, Vector3(lx, 1.92, 0.0))
			_add_mesh(back_root, _box_mesh(Vector3(1.06, 0.26, 0.94)), mat_wall_trim, Vector3(lx, 0.60, 0.04))
			_add_mesh(back_root, _box_mesh(Vector3(1.06, 0.20, 0.94)), mat_wall_trim, Vector3(lx, 3.66, 0.04))

		for ax in [-1.5, 1.5]:
			_add_mesh(
				back_root,
				_box_mesh(Vector3(2.12, 3.35, 0.24)),
				mat_recess,
				Vector3(ax, 2.05, -0.22),
				Vector3.ZERO,
				"",
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			_add_mesh(back_root, _box_mesh(Vector3(2.22, 0.28, 0.72)), mat_wall_trim, Vector3(ax, 3.56, 0.0))
			_add_mesh(back_root, _box_mesh(Vector3(0.68, 0.24, 0.70)), mat_wall, Vector3(ax - 0.82, 3.28, 0.0), Vector3(0.0, 0.0, 36.0))
			_add_mesh(back_root, _box_mesh(Vector3(0.68, 0.24, 0.70)), mat_wall, Vector3(ax + 0.82, 3.28, 0.0), Vector3(0.0, 0.0, -36.0))
			_add_mesh(back_root, _box_mesh(Vector3(2.04, 0.14, 0.16)), _mat_wood_dark, Vector3(ax, 2.98, -0.10))

	# Overhead stone archway lintel spanning above the central temple staircase opening (z = -5.5)
	_add_mesh(enclosure, _box_mesh(Vector3(5.6, 0.68, 0.92)), mat_wall, Vector3(0.0, 4.78, -5.5))
	_add_mesh(enclosure, _box_mesh(Vector3(5.8, 0.22, 1.08)), mat_wall_trim, Vector3(0.0, 4.38, -5.46))
	_add_mesh(enclosure, _box_mesh(Vector3(6.0, 0.20, 1.24)), _mat_wood_dark, Vector3(0.0, 5.18, -5.42))


func _build_courtyard_floor() -> void:
	# Main solid StaticBody3D floor: top surface sits strictly at y = 0.0 (X: -11..11)
	var floor_body := StaticBody3D.new()
	floor_body.name = "CourtyardFloor"
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	add_child(floor_body)

	var col_shape := CollisionShape3D.new()
	col_shape.name = "FloorCollision"
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(22.0, 1.0, 10.0)
	col_shape.shape = box_shape
	floor_body.add_child(col_shape)

	_add_mesh(
		floor_body,
		_box_mesh(Vector3(22.0, 1.0, 10.0), 16, 8),
		_mat_floor_stone,
		Vector3.ZERO,
		Vector3.ZERO,
		"FloorMesh",
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	)

	var decor := Node3D.new()
	decor.name = "FloorDecor"
	add_child(decor)

	# Stylized flagstone inlay pattern across the courtyard
	var tile_w: float = 2.0
	var tile_d: float = 1.8
	var tile_mesh := _box_mesh(Vector3(tile_w - 0.12, 0.012, tile_d - 0.12))
	for ix in range(-5, 6):
		for iz in range(-2, 3):
			var dist_sq: float = float(ix * ix) * 1.1 + float(iz * iz)
			if dist_sq < 2.2:
				continue
			var tile_mat: ShaderMaterial = _mat_stone_light if (ix + iz) % 2 == 0 else _mat_stone_dark
			_add_mesh(
				decor,
				tile_mesh,
				tile_mat,
				Vector3(float(ix) * tile_w, 0.004, float(iz) * tile_d),
				Vector3.ZERO,
				"",
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)

	# Subtle stone walkway runners leading from the medallion toward the temple stairs
	_add_mesh(
		decor,
		_box_mesh(Vector3(3.6, 0.014, 2.2)),
		_mat_stone_light,
		Vector3(0.0, 0.005, -2.95),
		Vector3.ZERO,
		"StairWalkway",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	# Center golden Yin-Yang-inspired medallion at y = 0.01
	var medallion := Node3D.new()
	medallion.name = "CenterMedallion"
	medallion.position = Vector3(0.0, 0.01, 0.0)
	decor.add_child(medallion)

	var outer_ring := TorusMesh.new()
	outer_ring.inner_radius = 1.62
	outer_ring.outer_radius = 1.92
	outer_ring.rings = 24
	outer_ring.ring_segments = 6
	var outer_ring_mi := _add_mesh(
		medallion,
		outer_ring,
		_mat_gold,
		Vector3(0.0, 0.006, 0.0),
		Vector3.ZERO,
		"OuterGoldRing",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	outer_ring_mi.scale = Vector3(1.0, 0.25, 1.0)

	var inner_ring := TorusMesh.new()
	inner_ring.inner_radius = 1.24
	inner_ring.outer_radius = 1.38
	inner_ring.rings = 24
	inner_ring.ring_segments = 6
	var inner_ring_mi := _add_mesh(
		medallion,
		inner_ring,
		_mat_gold,
		Vector3(0.0, 0.008, 0.0),
		Vector3.ZERO,
		"InnerGoldRing",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	inner_ring_mi.scale = Vector3(1.0, 0.25, 1.0)

	_add_mesh(
		medallion,
		_cylinder_mesh(1.26, 1.26, 0.014, 24),
		_mat_stone_dark,
		Vector3(0.0, 0.002, 0.0),
		Vector3.ZERO,
		"MedallionDarkBase",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	var half_light := _add_mesh(
		medallion,
		_box_mesh(Vector3(1.26, 0.016, 2.38)),
		_mat_stone_light,
		Vector3(0.58, 0.003, 0.0),
		Vector3.ZERO,
		"MedallionLightHalf",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	half_light.scale = Vector3(0.82, 1.0, 0.80)

	_add_mesh(
		medallion,
		_cylinder_mesh(0.62, 0.62, 0.018, 16),
		_mat_stone_light,
		Vector3(0.0, 0.004, -0.60),
		Vector3.ZERO,
		"MedallionLightLobe",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	_add_mesh(
		medallion,
		_cylinder_mesh(0.62, 0.62, 0.018, 16),
		_mat_stone_dark,
		Vector3(0.0, 0.004, 0.60),
		Vector3.ZERO,
		"MedallionDarkLobe",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	_add_mesh(
		medallion,
		_cylinder_mesh(0.18, 0.18, 0.022, 12),
		_mat_stone_dark,
		Vector3(0.0, 0.006, -0.60),
		Vector3.ZERO,
		"MedallionDarkEye",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	_add_mesh(
		medallion,
		_cylinder_mesh(0.18, 0.18, 0.022, 12),
		_mat_stone_light,
		Vector3(0.0, 0.006, 0.60),
		Vector3.ZERO,
		"MedallionLightEye",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	# Courtyard border curbs & split wooden back railing (central opening for temple stairs)
	var border := Node3D.new()
	border.name = "StoneCurbAndRailing"
	add_child(border)

	_add_mesh(border, _box_mesh(Vector3(7.9, 0.34, 0.48)), _mat_stone_light, Vector3(-7.05, 0.17, -4.2), Vector3.ZERO, "BackCurbLeft")
	_add_mesh(border, _box_mesh(Vector3(7.9, 0.34, 0.48)), _mat_stone_light, Vector3(7.05, 0.17, -4.2), Vector3.ZERO, "BackCurbRight")
	_add_mesh(border, _box_mesh(Vector3(22.0, 0.20, 0.36)), _mat_stone_light, Vector3(0.0, 0.10, 4.82), Vector3.ZERO, "FrontCurb")
	_add_mesh(border, _box_mesh(Vector3(0.45, 0.28, 9.4)), _mat_stone_light, Vector3(-10.78, 0.14, 0.3), Vector3.ZERO, "LeftCurb")
	_add_mesh(border, _box_mesh(Vector3(0.45, 0.28, 9.4)), _mat_stone_light, Vector3(10.78, 0.14, 0.3), Vector3.ZERO, "RightCurb")

	var post_mesh := _box_mesh(Vector3(0.16, 1.05, 0.16))
	var cap_mesh := _box_mesh(Vector3(0.22, 0.07, 0.22))
	var baluster_mesh := _box_mesh(Vector3(0.06, 0.72, 0.06))
	var brace_mesh := _box_mesh(Vector3(0.56, 0.045, 0.05))

	for side_val in [-1.0, 1.0]:
		var side: float = side_val
		var rail_center_x: float = side * 6.95
		_add_mesh(border, _box_mesh(Vector3(7.4, 0.10, 0.14)), _mat_wood_dark, Vector3(rail_center_x, 1.24, -4.2))
		_add_mesh(border, _box_mesh(Vector3(7.4, 0.06, 0.09)), _mat_wood_dark, Vector3(rail_center_x, 0.80, -4.2))
		_add_mesh(border, _box_mesh(Vector3(7.4, 0.08, 0.11)), _mat_wood_dark, Vector3(rail_center_x, 0.44, -4.2))

		for j in range(4):
			var px: float = side * (3.4 + float(j) * 2.2)
			_add_mesh(border, post_mesh, _mat_wood_dark, Vector3(px, 0.86, -4.2))
			_add_mesh(border, cap_mesh, _mat_crimson, Vector3(px, 1.40, -4.2))
			if j < 3:
				var bx: float = side * (4.5 + float(j) * 2.2)
				_add_mesh(border, baluster_mesh, _mat_wood_dark, Vector3(bx, 0.82, -4.2))
				_add_mesh(border, brace_mesh, _mat_crimson, Vector3(bx - side * 0.52, 0.62, -4.2), Vector3(0.0, 0.0, 28.0 * side))
				_add_mesh(border, brace_mesh, _mat_crimson, Vector3(bx + side * 0.52, 1.02, -4.2), Vector3(0.0, 0.0, -28.0 * side))


func _build_temple_hall() -> void:
	var temple := Node3D.new()
	temple.name = "TempleHall"
	add_child(temple)

	# 1. Elevated stone foundation veranda (z = -5.6..-9.6, top at y = 1.0)
	_add_mesh(temple, _box_mesh(Vector3(16.6, 1.0, 4.0)), _mat_stone_dark, Vector3(0.0, 0.5, -7.6), Vector3.ZERO, "VerandaBase")
	_add_mesh(temple, _box_mesh(Vector3(16.9, 0.14, 4.25)), _mat_stone_light, Vector3(0.0, 0.98, -7.6), Vector3.ZERO, "VerandaCap")
	# Side stone plinth extension walls framing the temple platform
	_add_mesh(temple, _box_mesh(Vector3(3.8, 0.72, 1.4)), _mat_stone_dark, Vector3(-10.1, 0.36, -6.2))
	_add_mesh(temple, _box_mesh(Vector3(3.8, 0.72, 1.4)), _mat_stone_dark, Vector3(10.1, 0.36, -6.2))

	# 2. Stepped stone temple staircase leading from y = 0.0 (z = -4.2) to y = 1.0 (z = -5.6)
	var step_count: int = 5
	for s in range(step_count):
		var frac: float = float(s + 1) / float(step_count)
		var step_h: float = 1.0 * frac
		var step_z: float = -4.2 - float(s) * 0.28 - 0.14
		var step_mat: ShaderMaterial = _mat_stone_light if s % 2 == 0 else _mat_stone_main
		_add_mesh(
			temple,
			_box_mesh(Vector3(4.5, step_h, 0.30)),
			step_mat,
			Vector3(0.0, step_h * 0.5, step_z),
			Vector3.ZERO,
			"TempleStep_%d" % (s + 1)
		)

	# Low sloped stone stair cheeks flanking the steps
	for side_val in [-1.0, 1.0]:
		var sx: float = float(side_val) * 2.48
		_add_mesh(temple, _box_mesh(Vector3(0.46, 0.42, 1.95)), _mat_stone_light, Vector3(sx, 0.48, -4.92), Vector3(31.0, 0.0, 0.0))

	# 3. Vermilion main temple facade wall (z = -7.8..-9.2, sitting on y = 1.0 veranda)
	var hall_y: float = 1.0
	var wall_z: float = -8.25
	_add_mesh(temple, _box_mesh(Vector3(14.2, 5.2, 1.55)), _mat_vermilion, Vector3(0.0, hall_y + 2.6, wall_z - 0.65), Vector3.ZERO, "HallBody")
	_add_mesh(temple, _box_mesh(Vector3(14.6, 0.32, 1.85)), _mat_stone_dark, Vector3(0.0, hall_y + 0.16, wall_z - 0.55), Vector3.ZERO, "HallBasePlinth")

	# Dark timber facade framing columns
	var wall_cols: Array[float] = [-6.8, -2.5, 2.5, 6.8]
	for cx in wall_cols:
		_add_mesh(temple, _box_mesh(Vector3(0.36, 5.1, 0.36)), _mat_wood_dark, Vector3(cx, hall_y + 2.55, wall_z + 0.14))

	# Central warm glowing lattice-paper double doors
	_add_mesh(temple, _box_mesh(Vector3(3.8, 3.65, 0.16)), _mat_wood_dark, Vector3(0.0, hall_y + 1.825, wall_z + 0.16), Vector3.ZERO, "DoorFrame")
	_add_mesh(
		temple,
		_box_mesh(Vector3(3.36, 3.22, 0.10)),
		_mat_paper_glow,
		Vector3(0.0, hall_y + 1.72, wall_z + 0.21),
		Vector3.ZERO,
		"MainLatticeDoorsGlow",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	# Criss-cross wooden lattice muntins on the central doors
	_add_mesh(temple, _box_mesh(Vector3(0.14, 3.28, 0.12)), _mat_wood_dark, Vector3(0.0, hall_y + 1.72, wall_z + 0.24))
	for gx in [-1.1, -0.55, 0.55, 1.1]:
		_add_mesh(temple, _box_mesh(Vector3(0.06, 3.22, 0.10)), _mat_wood_dark, Vector3(gx, hall_y + 1.72, wall_z + 0.24))
	for gy in [0.7, 1.35, 2.0, 2.65]:
		_add_mesh(temple, _box_mesh(Vector3(3.40, 0.06, 0.10)), _mat_wood_dark, Vector3(0.0, hall_y + gy, wall_z + 0.24))

	# Flanking glowing lattice-paper temple windows
	for side_val in [-1.0, 1.0]:
		var wx: float = float(side_val) * 4.65
		_add_mesh(temple, _box_mesh(Vector3(2.8, 2.15, 0.16)), _mat_wood_dark, Vector3(wx, hall_y + 2.55, wall_z + 0.16))
		_add_mesh(
			temple,
			_box_mesh(Vector3(2.42, 1.78, 0.10)),
			_mat_paper_glow,
			Vector3(wx, hall_y + 2.55, wall_z + 0.21),
			Vector3.ZERO,
			"",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		for mx in [-0.75, 0.0, 0.75]:
			_add_mesh(temple, _box_mesh(Vector3(0.06, 1.78, 0.10)), _mat_wood_dark, Vector3(wx + mx, hall_y + 2.55, wall_z + 0.24))
		for my in [-0.45, 0.0, 0.45]:
			_add_mesh(temple, _box_mesh(Vector3(2.42, 0.06, 0.10)), _mat_wood_dark, Vector3(wx, hall_y + 2.55 + my, wall_z + 0.24))

	# Warm entrance doorway spill light
	var door_light := OmniLight3D.new()
	door_light.name = "TempleDoorGlow"
	door_light.position = Vector3(0.0, hall_y + 2.4, -7.2)
	door_light.light_color = Color(1.0, 0.68, 0.34)
	door_light.light_energy = 1.9
	door_light.omni_range = 7.5
	door_light.shadow_enabled = false
	temple.add_child(door_light)

	# 4. Golden calligraphic plaque mounted above the main archway
	var plaque := Node3D.new()
	plaque.name = "TemplePlaque"
	plaque.position = Vector3(0.0, hall_y + 4.28, -7.92)
	temple.add_child(plaque)
	_add_mesh(plaque, _box_mesh(Vector3(3.35, 1.05, 0.16)), _mat_wood_dark, Vector3.ZERO)
	_add_mesh(plaque, _box_mesh(Vector3(3.05, 0.80, 0.18)), _mat_crimson, Vector3(0.0, 0.0, 0.02))
	_add_mesh(plaque, _box_mesh(Vector3(3.45, 0.10, 0.22)), _mat_gold, Vector3(0.0, 0.50, 0.02))
	_add_mesh(plaque, _box_mesh(Vector3(3.45, 0.10, 0.22)), _mat_gold, Vector3(0.0, -0.50, 0.02))
	_add_mesh(plaque, _box_mesh(Vector3(0.10, 1.08, 0.22)), _mat_gold, Vector3(-1.67, 0.0, 0.02))
	_add_mesh(plaque, _box_mesh(Vector3(0.10, 1.08, 0.22)), _mat_gold, Vector3(1.67, 0.0, 0.02))
	# Stylized raised golden calligraphic stroke reliefs (3 balanced emblem blocks)
	for g_idx in range(3):
		var gx: float = (float(g_idx) - 1.0) * 0.88
		_add_mesh(plaque, _box_mesh(Vector3(0.46, 0.08, 0.06)), _mat_gold, Vector3(gx, 0.18, 0.13))
		_add_mesh(plaque, _box_mesh(Vector3(0.09, 0.44, 0.06)), _mat_gold, Vector3(gx, -0.02, 0.13))
		_add_mesh(plaque, _box_mesh(Vector3(0.38, 0.07, 0.06)), _mat_gold, Vector3(gx, -0.14, 0.13))

	# 5. Front veranda crimson colonnade pillars (z = -6.0)
	var pillar_xs: Array[float] = [-7.2, -2.8, 2.8, 7.2]
	var pillar_z: float = -6.0
	for idx in range(pillar_xs.size()):
		var px: float = pillar_xs[idx]
		var p_root := Node3D.new()
		p_root.name = "TemplePillar_%d" % (idx + 1)
		p_root.position = Vector3(px, hall_y, pillar_z)
		temple.add_child(p_root)

		_add_mesh(p_root, _box_mesh(Vector3(1.06, 0.28, 1.06)), _mat_stone_light, Vector3(0.0, 0.14, 0.0))
		_add_mesh(p_root, _cylinder_mesh(0.40, 0.48, 0.28, 8), _mat_stone_dark, Vector3(0.0, 0.42, 0.0))
		_add_mesh(p_root, _cylinder_mesh(0.30, 0.35, 4.45, 10), _mat_crimson, Vector3(0.0, 2.78, 0.0))

		_add_mesh(p_root, _cylinder_mesh(0.38, 0.38, 0.10, 10), _mat_gold, Vector3(0.0, 0.68, 0.0))
		_add_mesh(p_root, _cylinder_mesh(0.35, 0.35, 0.08, 10), _mat_gold, Vector3(0.0, 2.78, 0.0))
		_add_mesh(p_root, _cylinder_mesh(0.35, 0.35, 0.10, 10), _mat_gold, Vector3(0.0, 4.92, 0.0))

		# Faceted dougong bracket capital
		_add_mesh(p_root, _box_mesh(Vector3(0.88, 0.22, 0.88)), _mat_wood_dark, Vector3(0.0, 5.14, 0.0))
		_add_mesh(p_root, _box_mesh(Vector3(1.28, 0.18, 1.16)), _mat_crimson, Vector3(0.0, 5.34, 0.0))
		_add_mesh(p_root, _box_mesh(Vector3(1.52, 0.14, 1.36)), _mat_gold, Vector3(0.0, 5.50, 0.0))

	# Horizontal veranda tie beams spanning the colonnade
	_add_mesh(temple, _box_mesh(Vector3(16.8, 0.42, 0.72)), _mat_crimson, Vector3(0.0, hall_y + 4.78, pillar_z))
	_add_mesh(temple, _box_mesh(Vector3(17.6, 0.34, 1.02)), _mat_wood_dark, Vector3(0.0, hall_y + 5.26, pillar_z))
	_add_mesh(temple, _box_mesh(Vector3(18.2, 0.16, 1.12)), _mat_gold, Vector3(0.0, hall_y + 5.48, pillar_z))

	# 6. Sweeping Double-Tiered Dark-Jade Low-Poly Pagoda Roof
	var roof := Node3D.new()
	roof.name = "PagodaRoof"
	roof.position = Vector3(0.0, hall_y + 5.65, -7.25)
	temple.add_child(roof)

	# Lower sweeping eaves (front & back slopes)
	_add_mesh(roof, _box_mesh(Vector3(18.8, 0.26, 3.6)), _mat_jade_roof, Vector3(0.0, 0.42, 1.25), Vector3(17.0, 0.0, 0.0), "RoofLowerFront")
	_add_mesh(roof, _box_mesh(Vector3(18.8, 0.26, 3.4)), _mat_jade_roof, Vector3(0.0, 0.42, -1.65), Vector3(-17.0, 0.0, 0.0), "RoofLowerBack")

	# Upturned lower corner eaves & golden finials
	for side_val in [-1.0, 1.0]:
		var sx: float = float(side_val)
		_add_mesh(roof, _box_mesh(Vector3(3.1, 0.22, 4.0)), _mat_jade_accent, Vector3(sx * 9.8, 0.70, 0.85), Vector3(14.0, 0.0, sx * 22.0))
		_add_mesh(roof, _cylinder_mesh(0.05, 0.15, 1.05, 6), _mat_gold, Vector3(sx * 11.1, 1.42, 1.35), Vector3(0.0, 0.0, sx * -28.0))

	# Ribbed low-poly jade tile ridges across the lower front slope
	var rib_mesh := _box_mesh(Vector3(0.16, 0.12, 3.66))
	for i in range(-10, 11):
		_add_mesh(
			roof,
			rib_mesh,
			_mat_stone_dark,
			Vector3(float(i) * 0.88, 0.50, 1.26),
			Vector3(17.0, 0.0, 0.0),
			"",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)

	# Upper clerestory tier neck with glowing accent windows
	_add_mesh(roof, _box_mesh(Vector3(11.6, 0.96, 2.35)), _mat_crimson, Vector3(0.0, 1.18, -0.20), Vector3.ZERO, "UpperTierNeck")
	_add_mesh(roof, _box_mesh(Vector3(12.2, 0.16, 2.52)), _mat_gold, Vector3(0.0, 1.66, -0.20), Vector3.ZERO, "UpperTierTrim")
	for wx in [-3.4, 0.0, 3.4]:
		_add_mesh(
			roof,
			_box_mesh(Vector3(1.6, 0.42, 0.10)),
			_mat_paper_glow,
			Vector3(wx, 1.18, 0.98),
			Vector3.ZERO,
			"",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)

	# Upper sweeping pagoda roof
	_add_mesh(roof, _box_mesh(Vector3(14.6, 0.24, 2.85)), _mat_jade_roof, Vector3(0.0, 2.02, 0.72), Vector3(22.0, 0.0, 0.0), "RoofUpperFront")
	_add_mesh(roof, _box_mesh(Vector3(14.6, 0.24, 2.85)), _mat_jade_roof, Vector3(0.0, 2.02, -1.12), Vector3(-22.0, 0.0, 0.0), "RoofUpperBack")
	for side_val in [-1.0, 1.0]:
		var sx: float = float(side_val)
		_add_mesh(roof, _box_mesh(Vector3(2.3, 0.20, 3.2)), _mat_jade_accent, Vector3(sx * 7.6, 2.26, -0.20), Vector3(0.0, 0.0, sx * 24.0))

	# Golden ridge beam, central angular dharma finial, and upturned ridge dragon-tail finials
	_add_mesh(roof, _box_mesh(Vector3(14.8, 0.30, 0.38)), _mat_gold, Vector3(0.0, 2.56, -0.20), Vector3.ZERO, "RoofRidge")
	_add_mesh(roof, PS1Materials.make_tapered_limb(0.32, 0.32, 0.62, 0.62, 0.28, 6), _mat_gold, Vector3(0.0, 2.84, -0.20), Vector3.ZERO, "RoofCenterOrbBase")
	_add_mesh(roof, PS1Materials.make_tapered_limb(0.62, 0.62, 0.12, 0.12, 0.44, 6), _mat_gold, Vector3(0.0, 3.20, -0.20), Vector3.ZERO, "RoofCenterOrb")
	_add_mesh(roof, _cylinder_mesh(0.04, 0.16, 0.92, 6), _mat_gold, Vector3(-7.45, 2.98, -0.20), Vector3(0.0, 0.0, 24.0), "RidgeFinialLeft")
	_add_mesh(roof, _cylinder_mesh(0.04, 0.16, 0.92, 6), _mat_gold, Vector3(7.45, 2.98, -0.20), Vector3(0.0, 0.0, -24.0), "RidgeFinialRight")


func _build_courtyard_props() -> void:
	var props := Node3D.new()
	props.name = "CourtyardProps"
	add_child(props)

	# 2 Wooden Wing Chun / Shaolin Training Dummies (Muk Yan Jong)
	_build_training_dummy(props, Vector3(-6.8, 0.0, -3.3), 18.0, "MukYanJong_Left")
	_build_training_dummy(props, Vector3(6.8, 0.0, -3.3), -18.0, "MukYanJong_Right")

	# 2 Stone Courtyard Lantern Towers (Toro)
	_build_stone_toro(props, Vector3(-3.85, 0.0, -3.45), "StoneToro_Left")
	_build_stone_toro(props, Vector3(3.85, 0.0, -3.45), "StoneToro_Right")

	# 2 Stone Guardian Lion Pedestals flanking the temple staircase
	_build_guardian_lion(props, Vector3(-2.95, 0.0, -4.35), 14.0, "GuardianLion_Left")
	_build_guardian_lion(props, Vector3(2.95, 0.0, -4.35), -14.0, "GuardianLion_Right")


func _get_prop_material_map() -> Dictionary:
	return {
		"StoneDark": _mat_stone_dark,
		"StoneLight": _mat_stone_light,
		"StoneLion": _mat_stone_lion,
		"WoodDark": _mat_wood_dark,
		"WoodWarm": _mat_wood_warm,
		"Crimson": _mat_crimson,
		"Gold": _mat_gold,
		"Bronze": _mat_bronze,
		"ToroGlow": _mat_toro_glow,
	}


func _build_training_dummy(parent: Node, pos: Vector3, rot_y_deg: float, node_name: String) -> void:
	var dummy := Node3D.new()
	dummy.name = node_name
	dummy.position = pos
	dummy.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	parent.add_child(dummy)

	var loaded: Array[MeshInstance3D] = GLTFModelLoader.attach_all_meshes(
		dummy,
		"res://assets/models/prop_training_dummy.glb",
		_get_prop_material_map()
	)
	if loaded.is_empty():
		# Heavy timber floor stand & vertical side posts
		_add_mesh(dummy, _box_mesh(Vector3(1.18, 0.12, 0.24)), _mat_wood_dark, Vector3(0.0, 0.06, -0.05))
		_add_mesh(dummy, _box_mesh(Vector3(0.24, 0.12, 0.92)), _mat_wood_dark, Vector3(0.0, 0.06, 0.0))
		_add_mesh(dummy, _box_mesh(Vector3(0.11, 1.52, 0.11)), _mat_wood_dark, Vector3(-0.48, 0.80, -0.08))
		_add_mesh(dummy, _box_mesh(Vector3(0.11, 1.52, 0.11)), _mat_wood_dark, Vector3(0.48, 0.80, -0.08))
		# Two horizontal mounting slats holding the dummy trunk
		_add_mesh(dummy, _box_mesh(Vector3(1.14, 0.10, 0.08)), _mat_wood_dark, Vector3(0.0, 1.24, -0.08))
		_add_mesh(dummy, _box_mesh(Vector3(1.14, 0.10, 0.08)), _mat_wood_dark, Vector3(0.0, 0.78, -0.08))

		# Main vertical faceted wooden dummy trunk
		_add_mesh(dummy, _cylinder_mesh(0.135, 0.145, 1.72, 6), _mat_wood_warm, Vector3(0.0, 1.02, 0.04))
		# Decorative dark top cap & gold binding band
		_add_mesh(dummy, _cylinder_mesh(0.14, 0.14, 0.08, 6), _mat_gold, Vector3(0.0, 1.84, 0.04))
		_add_mesh(dummy, _cylinder_mesh(0.15, 0.15, 0.06, 6), _mat_crimson, Vector3(0.0, 1.56, 0.04))

		# Two upper staggered Wing Chun arms protruding forward
		_add_mesh(dummy, _cylinder_mesh(0.032, 0.048, 0.56, 6), _mat_wood_warm, Vector3(-0.10, 1.42, 0.28), Vector3(84.0, 14.0, 0.0))
		_add_mesh(dummy, _cylinder_mesh(0.032, 0.048, 0.56, 6), _mat_wood_warm, Vector3(0.10, 1.32, 0.28), Vector3(84.0, -14.0, 0.0))
		# Middle thrusting arm
		_add_mesh(dummy, _cylinder_mesh(0.030, 0.046, 0.52, 6), _mat_wood_warm, Vector3(0.0, 1.04, 0.28), Vector3(90.0, 0.0, 0.0))
		# Lower bent wooden knee/leg arm
		_add_mesh(dummy, _cylinder_mesh(0.042, 0.056, 0.44, 6), _mat_wood_warm, Vector3(0.0, 0.62, 0.22), Vector3(68.0, 0.0, 0.0))
		_add_mesh(dummy, _cylinder_mesh(0.034, 0.044, 0.42, 6), _mat_wood_warm, Vector3(0.0, 0.36, 0.38), Vector3(12.0, 0.0, 0.0))


func _build_stone_toro(parent: Node, pos: Vector3, node_name: String) -> void:
	var toro := Node3D.new()
	toro.name = node_name
	toro.position = pos
	parent.add_child(toro)

	var loaded: Array[MeshInstance3D] = GLTFModelLoader.attach_all_meshes(
		toro,
		"res://assets/models/prop_stone_toro.glb",
		_get_prop_material_map()
	)
	if loaded.is_empty():
		# Hexagonal base, pillar, middle tray, warm firebox, pyramidal stone cap & lotus finial
		_add_mesh(toro, _cylinder_mesh(0.38, 0.46, 0.22, 6), _mat_stone_dark, Vector3(0.0, 0.11, 0.0))
		_add_mesh(toro, _cylinder_mesh(0.18, 0.22, 0.96, 6), _mat_stone_light, Vector3(0.0, 0.70, 0.0))
		_add_mesh(toro, _cylinder_mesh(0.42, 0.28, 0.18, 6), _mat_stone_dark, Vector3(0.0, 1.26, 0.0))

		# Warm glowing firebox core with 4 thin stone corner mullions
		_add_mesh(
			toro,
			_cylinder_mesh(0.19, 0.19, 0.34, 6),
			_mat_toro_glow,
			Vector3(0.0, 1.52, 0.0),
			Vector3.ZERO,
			"FireboxGlow",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		for i in range(4):
			var a: float = float(i) * PI * 0.5 + PI * 0.25
			_add_mesh(toro, _box_mesh(Vector3(0.06, 0.38, 0.06)), _mat_stone_light, Vector3(cos(a) * 0.23, 1.52, sin(a) * 0.23))

		# Sweeping low-poly stone pagoda cap & angular gold-tipped finial
		_add_mesh(toro, _cylinder_mesh(0.10, 0.58, 0.38, 6), _mat_stone_dark, Vector3(0.0, 1.88, 0.0))
		_add_mesh(toro, PS1Materials.make_tapered_limb(0.22, 0.22, 0.04, 0.04, 0.24, 6), _mat_gold, Vector3(0.0, 2.16, 0.0))

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.54, 0.15)
	light.light_color = Color(1.0, 0.66, 0.28)
	light.light_energy = 1.05
	light.omni_range = 4.2
	light.shadow_enabled = false
	toro.add_child(light)


func _build_guardian_lion(parent: Node, pos: Vector3, rot_y_deg: float, node_name: String) -> void:
	var lion := Node3D.new()
	lion.name = node_name
	lion.position = pos
	lion.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	parent.add_child(lion)

	var loaded: Array[MeshInstance3D] = GLTFModelLoader.attach_all_meshes(
		lion,
		"res://assets/models/prop_guardian_lion.glb",
		_get_prop_material_map()
	)
	if loaded.is_empty():
		# Carved stone pedestal
		_add_mesh(lion, _box_mesh(Vector3(0.96, 0.22, 1.04)), _mat_stone_dark, Vector3(0.0, 0.11, 0.0))
		_add_mesh(lion, _box_mesh(Vector3(0.82, 0.68, 0.88)), _mat_stone_light, Vector3(0.0, 0.56, 0.0))
		_add_mesh(lion, _box_mesh(Vector3(0.94, 0.14, 1.00)), _mat_stone_dark, Vector3(0.0, 0.96, 0.0))

		# Low-poly seated guardian lion statue on top of pedestal (base y = 1.03)
		var sy: float = 1.03
		_add_mesh(lion, _box_mesh(Vector3(0.56, 0.34, 0.64)), _mat_stone_lion, Vector3(0.0, sy + 0.17, -0.06))
		# Broad chest angled upright
		_add_mesh(lion, _box_mesh(Vector3(0.50, 0.54, 0.38)), _mat_stone_lion, Vector3(0.0, sy + 0.44, 0.10), Vector3(-16.0, 0.0, 0.0))
		# Front legs
		_add_mesh(lion, _box_mesh(Vector3(0.14, 0.42, 0.16)), _mat_stone_lion, Vector3(-0.18, sy + 0.21, 0.26))
		_add_mesh(lion, _box_mesh(Vector3(0.14, 0.42, 0.16)), _mat_stone_lion, Vector3(0.18, sy + 0.21, 0.26))
		# Faceted angular lion head, mane & snout
		_add_mesh(lion, PS1Materials.make_tapered_limb(0.56, 0.56, 0.42, 0.42, 0.48, 6), _mat_stone_dark, Vector3(0.0, sy + 0.78, 0.16))
		_add_mesh(lion, _box_mesh(Vector3(0.32, 0.28, 0.28)), _mat_stone_lion, Vector3(0.0, sy + 0.78, 0.26))
		_add_mesh(lion, _box_mesh(Vector3(0.22, 0.14, 0.18)), _mat_stone_light, Vector3(0.0, sy + 0.72, 0.40))
		# Gold angular guardian bell collar accent
		_add_mesh(lion, PS1Materials.make_tapered_limb(0.14, 0.14, 0.08, 0.08, 0.14, 5), _mat_gold, Vector3(0.0, sy + 0.54, 0.30))


func _build_braziers() -> void:
	var prop_mats: Dictionary = _get_prop_material_map()
	var positions: Array[Vector3] = [
		Vector3(-5.0, 0.0, -3.25),
		Vector3(5.0, 0.0, -3.25),
	]
	for idx in range(positions.size()):
		var brazier := Node3D.new()
		brazier.name = "IncenseBrazier_%d" % (idx + 1)
		brazier.position = positions[idx]
		add_child(brazier)

		var loaded: Array[MeshInstance3D] = GLTFModelLoader.attach_all_meshes(
			brazier,
			"res://assets/models/prop_incense_brazier.glb",
			prop_mats
		)
		if loaded.is_empty():
			_add_mesh(brazier, _cylinder_mesh(0.76, 0.84, 0.16, 8), _mat_stone_dark, Vector3(0.0, 0.08, 0.0))

			for leg_i in range(3):
				var angle_rad: float = float(leg_i) * TAU / 3.0
				var leg_pos := Vector3(cos(angle_rad) * 0.36, 0.52, sin(angle_rad) * 0.36)
				var leg := _add_mesh(brazier, _cylinder_mesh(0.07, 0.09, 0.84, 6), _mat_bronze, leg_pos)
				leg.rotation = Vector3(-sin(angle_rad) * 0.16, 0.0, cos(angle_rad) * 0.16)

			_add_mesh(brazier, _cylinder_mesh(0.66, 0.38, 0.52, 10), _mat_bronze, Vector3(0.0, 1.06, 0.0))
			var rim := TorusMesh.new()
			rim.inner_radius = 0.58
			rim.outer_radius = 0.69
			rim.rings = 16
			rim.ring_segments = 6
			_add_mesh(brazier, rim, _mat_gold, Vector3(0.0, 1.32, 0.0))

			var handle := TorusMesh.new()
			handle.inner_radius = 0.10
			handle.outer_radius = 0.135
			handle.rings = 12
			handle.ring_segments = 6
			_add_mesh(brazier, handle, _mat_gold, Vector3(-0.66, 1.06, 0.0), Vector3(0.0, 90.0, 0.0))
			_add_mesh(brazier, handle, _mat_gold, Vector3(0.66, 1.06, 0.0), Vector3(0.0, 90.0, 0.0))

		_add_mesh(
			brazier,
			_cylinder_mesh(0.50, 0.44, 0.10, 10),
			_mat_ember_core,
			Vector3(0.0, 1.30, 0.0),
			Vector3.ZERO,
			"EmberBed",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		var flame_outer := _add_mesh(
			brazier,
			_cylinder_mesh(0.02, 0.34, 0.68, 6),
			_mat_ember_core,
			Vector3(0.0, 1.66, 0.0),
			Vector3.ZERO,
			"FlameOuter",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		_add_mesh(
			flame_outer,
			_cylinder_mesh(0.01, 0.18, 0.44, 6),
			_mat_ember_inner,
			Vector3(0.0, -0.06, 0.0),
			Vector3.ZERO,
			"FlameInner",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)

		var fire_light := OmniLight3D.new()
		fire_light.name = "FireLight"
		fire_light.position = Vector3(0.0, 1.92, 0.25)
		fire_light.light_color = Color(1.0, 0.56, 0.22)
		fire_light.light_energy = 1.15
		fire_light.omni_range = 8.5
		fire_light.omni_attenuation = 1.35
		fire_light.shadow_enabled = false
		brazier.add_child(fire_light)

		_brazier_lights.append(fire_light)
		_brazier_base_energies.append(1.15)
		_brazier_embers.append(flame_outer)
		_brazier_phases.append(float(idx) * 2.17)

		# 5 rising translucent angular incense smoke puffs per brazier
		var puff_mesh := PS1Materials.make_tapered_limb(0.32, 0.30, 0.18, 0.20, 0.34, 5)
		for p_i in range(5):
			var puff := _add_mesh(
				self,
				puff_mesh,
				_mat_smoke,
				positions[idx] + Vector3(0.0, 2.0, 0.0),
				Vector3.ZERO,
				"SmokePuff_%d_%d" % [idx + 1, p_i + 1],
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			_smoke_puffs.append(puff)
			_smoke_origins.append(positions[idx] + Vector3(0.0, 1.95, 0.0))
			_smoke_phases.append(float(p_i) / 5.0 + float(idx) * 0.37)


func _build_lanterns() -> void:
	var lantern_xs: Array[float] = [-5.2, -2.0, 2.0, 5.2]
	var lantern_z: float = -5.65
	var hook_y: float = 6.52

	for idx in range(lantern_xs.size()):
		var pivot := Node3D.new()
		pivot.name = "PaperLantern_%d" % (idx + 1)
		pivot.position = Vector3(lantern_xs[idx], hook_y, lantern_z)
		add_child(pivot)

		_add_mesh(
			pivot,
			_cylinder_mesh(0.02, 0.02, 0.92, 6),
			_mat_cord,
			Vector3(0.0, -0.46, 0.0),
			Vector3.ZERO,
			"Cord",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)

		_add_mesh(pivot, _cylinder_mesh(0.16, 0.22, 0.11, 8), _mat_gold, Vector3(0.0, -0.94, 0.0))
		_add_mesh(pivot, _cylinder_mesh(0.22, 0.14, 0.11, 8), _mat_gold, Vector3(0.0, -1.78, 0.0))

		var lantern_upper := _add_mesh(
			pivot,
			PS1Materials.make_tapered_limb(0.74, 0.74, 0.40, 0.40, 0.42, 6),
			_mat_lantern_paper,
			Vector3(0.0, -1.16, 0.0),
			Vector3.ZERO,
			"LanternBody",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		lantern_upper.scale = Vector3(0.95, 1.0, 0.95)
		var lantern_lower := _add_mesh(
			pivot,
			PS1Materials.make_tapered_limb(0.40, 0.40, 0.74, 0.74, 0.42, 6),
			_mat_lantern_paper,
			Vector3(0.0, -1.56, 0.0),
			Vector3.ZERO,
			"LanternBodyLower",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		lantern_lower.scale = Vector3(0.95, 1.0, 0.95)

		_add_mesh(
			pivot,
			_cylinder_mesh(0.04, 0.09, 0.44, 6),
			_mat_tassel,
			Vector3(0.0, -2.06, 0.0),
			Vector3.ZERO,
			"Tassel",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)

		var glow_light := OmniLight3D.new()
		glow_light.position = Vector3(0.0, -1.36, 0.18)
		glow_light.light_color = Color(1.0, 0.48, 0.20)
		glow_light.light_energy = 0.92
		glow_light.omni_range = 4.0
		glow_light.shadow_enabled = false
		pivot.add_child(glow_light)

		_lantern_pivots.append(pivot)
		_lantern_phases.append(float(idx) * 1.45)


func _build_trees() -> void:
	var foliage := Node3D.new()
	foliage.name = "MountainTrees"
	add_child(foliage)

	# Flanking mountain pines & sakura cherry trees framing outside the enclosed courtyard walls
	_build_mountain_pine(foliage, Vector3(-11.0, 0.0, -3.5), 1.22, 12.0, "Pine_LeftFront")
	_build_sakura_tree(foliage, Vector3(-11.6, 0.0, -6.2), 1.28, -14.0, "Sakura_LeftBack")
	_build_mountain_pine(foliage, Vector3(-10.4, 0.0, -7.8), 1.12, 26.0, "Pine_LeftRear")

	_build_sakura_tree(foliage, Vector3(11.0, 0.0, -3.4), 1.24, 16.0, "Sakura_RightFront")
	_build_mountain_pine(foliage, Vector3(11.6, 0.0, -6.0), 1.30, -18.0, "Pine_RightBack")
	_build_sakura_tree(foliage, Vector3(10.4, 0.0, -7.6), 1.10, -24.0, "Sakura_RightRear")


func _build_mountain_pine(parent: Node, pos: Vector3, s: float, rot_y_deg: float, node_name: String) -> void:
	var tree := Node3D.new()
	tree.name = node_name
	tree.position = pos
	tree.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	tree.scale = Vector3.ONE * s
	parent.add_child(tree)

	# Angled faceted trunk (6-sided) & sweeping gnarled branches
	_add_mesh(tree, _cylinder_mesh(0.24, 0.38, 2.2, 6), _mat_trunk, Vector3(0.0, 1.05, 0.0), Vector3(4.0, 0.0, -10.0))
	_add_mesh(tree, _cylinder_mesh(0.16, 0.24, 2.4, 6), _mat_trunk, Vector3(0.30, 3.05, -0.10), Vector3(-6.0, 0.0, 14.0))
	_add_mesh(tree, _cylinder_mesh(0.09, 0.14, 1.6, 6), _mat_trunk, Vector3(-0.62, 3.35, 0.18), Vector3(8.0, 0.0, 54.0))
	_add_mesh(tree, _cylinder_mesh(0.08, 0.13, 1.4, 6), _mat_trunk, Vector3(0.76, 3.85, -0.22), Vector3(-8.0, 0.0, -48.0))

	# Tiered chunky 5-6 sided angular PS1 pine foliage clusters
	var clusters := [
		[Vector3(-1.18, 3.88, 0.28), Vector3(1.18, 0.72, 1.08), _mat_pine_dark, Vector3(0.0, 12.0, 6.0)],
		[Vector3(-0.78, 4.24, 0.14), Vector3(0.86, 0.60, 0.82), _mat_pine_mid, Vector3(0.0, 48.0, -4.0)],
		[Vector3(1.10, 4.30, -0.30), Vector3(1.12, 0.68, 1.00), _mat_pine_dark, Vector3(0.0, -24.0, -6.0)],
		[Vector3(0.82, 4.64, -0.12), Vector3(0.80, 0.56, 0.76), _mat_pine_mid, Vector3(0.0, 32.0, 5.0)],
		[Vector3(0.16, 4.88, -0.05), Vector3(1.36, 0.82, 1.22), _mat_pine_dark, Vector3(0.0, 20.0, 0.0)],
		[Vector3(-0.08, 5.30, 0.06), Vector3(0.94, 0.66, 0.88), _mat_pine_mid, Vector3(0.0, -38.0, 4.0)],
	]
	var canopy_base := PS1Materials.make_tapered_limb(2.1, 1.9, 0.78, 0.72, 0.95, 6)
	var canopy_cap := PS1Materials.make_tapered_limb(1.35, 1.25, 0.28, 0.28, 0.72, 5)
	for i in range(clusters.size()):
		var c: Array = clusters[i]
		var mesh: ArrayMesh = canopy_base if i % 2 == 0 else canopy_cap
		var mi := _add_mesh(tree, mesh, c[2], c[0], c[3])
		mi.scale = c[1]

	# Crisp angular prism peak cap on top canopy for classic silhouette
	_add_mesh(tree, _prism_mesh(Vector3(1.4, 0.85, 1.2)), _mat_pine_mid, Vector3(-0.06, 5.66, 0.06), Vector3(0.0, 35.0, 0.0))


func _build_sakura_tree(parent: Node, pos: Vector3, s: float, rot_y_deg: float, node_name: String) -> void:
	var tree := Node3D.new()
	tree.name = node_name
	tree.position = pos
	tree.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	tree.scale = Vector3.ONE * s
	parent.add_child(tree)

	# Leaning gnarled cherry trunk & forked branches (6-sided faceted)
	_add_mesh(tree, _cylinder_mesh(0.22, 0.36, 2.1, 6), _mat_trunk, Vector3(0.0, 1.0, 0.0), Vector3(5.0, 0.0, 9.0))
	_add_mesh(tree, _cylinder_mesh(0.14, 0.21, 1.9, 6), _mat_trunk, Vector3(-0.28, 2.75, 0.08), Vector3(-5.0, 0.0, -18.0))
	_add_mesh(tree, _cylinder_mesh(0.09, 0.14, 1.5, 6), _mat_trunk, Vector3(0.54, 2.95, -0.14), Vector3(8.0, 0.0, -48.0))
	_add_mesh(tree, _cylinder_mesh(0.08, 0.12, 1.4, 6), _mat_trunk, Vector3(-0.78, 3.62, 0.22), Vector3(6.0, 0.0, 44.0))

	# Chunky angular 5-6 sided PS1 cherry blossom clusters
	var clusters := [
		[Vector3(-0.20, 4.08, 0.12), Vector3(1.32, 0.82, 1.20), _mat_sakura_main, Vector3(6.0, 15.0, -4.0)],
		[Vector3(0.86, 3.68, -0.22), Vector3(1.04, 0.70, 0.96), _mat_sakura_light, Vector3(-5.0, 42.0, 6.0)],
		[Vector3(-1.12, 4.02, 0.34), Vector3(0.96, 0.66, 0.92), _mat_sakura_light, Vector3(8.0, -28.0, -6.0)],
		[Vector3(0.24, 4.58, -0.04), Vector3(0.92, 0.60, 0.86), _mat_sakura_light, Vector3(-4.0, 60.0, 4.0)],
		[Vector3(-0.62, 4.52, -0.20), Vector3(0.84, 0.56, 0.82), _mat_sakura_main, Vector3(5.0, -14.0, 5.0)],
	]
	var canopy_hex := PS1Materials.make_tapered_limb(1.85, 1.75, 1.25, 1.15, 1.15, 6)
	var canopy_pent := PS1Materials.make_tapered_limb(1.55, 1.45, 0.65, 0.62, 1.05, 5)
	for i in range(clusters.size()):
		var c: Array = clusters[i]
		var mesh: ArrayMesh = canopy_hex if i % 2 == 0 else canopy_pent
		var mi := _add_mesh(tree, mesh, c[2], c[0], c[3])
		mi.scale = c[1]


func _build_petals() -> void:
	var petals_root := Node3D.new()
	petals_root.name = "DriftingBlossomPetals"
	add_child(petals_root)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.09)

	# 24 deterministic pseudo-random drifting petals & warm autumn leaves
	for i in range(24):
		var fi: float = float(i)
		var mat: StandardMaterial3D = _mat_petal_pink if i % 4 != 0 else _mat_petal_autumn
		var start_x: float = fmod(fi * 3.17, 21.0) - 10.5
		var start_y: float = 0.8 + fmod(fi * 1.93, 5.4)
		var start_z: float = -3.8 + fmod(fi * 2.31, 5.8)

		var petal := _add_mesh(
			petals_root,
			quad,
			mat,
			Vector3(start_x, start_y, start_z),
			Vector3(fi * 27.0, fi * 41.0, fi * 19.0),
			"",
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		_petals.append(petal)
		_petal_base_x.append(start_x)
		_petal_base_y.append(start_y)
		_petal_base_z.append(start_z)
		_petal_speeds.append(0.45 + fmod(fi * 0.29, 0.55))
		_petal_sway_phases.append(fi * 1.37)
		_petal_tumble_speeds.append(Vector3(
			1.2 + fmod(fi * 0.53, 1.4),
			1.8 + fmod(fi * 0.41, 1.8),
			0.9 + fmod(fi * 0.67, 1.5)
		))


func _build_mountains_and_clouds() -> void:
	var vista := Node3D.new()
	vista.name = "DistantMountains"
	add_child(vista)

	# Stylized low-poly golden sun disc peeking over the far eastern ridges
	_add_mesh(
		vista,
		_cylinder_mesh(4.6, 4.6, 0.2, 24),
		_mat_sun_disc,
		Vector3(7.2, 10.4, -33.5),
		Vector3(90.0, 0.0, 0.0),
		"SunsetDisc",
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	# Three depth layers of faceted low-poly mountain peaks (z = -16 .. -34)
	var peaks := [
		# [x, y, z, radius, height, layer_idx, rot_y, segments, has_snow]
		[-17.2, 3.6, -16.8, 7.6, 12.8, 0, 18.0, 6, false],
		[-10.2, 2.2, -17.5, 6.2, 10.2, 0, 40.0, 5, false],
		[11.0, 2.6, -17.4, 6.8, 11.4, 0, 14.0, 6, false],
		[18.2, 4.0, -16.6, 8.0, 13.8, 0, 32.0, 6, false],

		[-22.8, 5.2, -23.0, 10.6, 16.6, 1, 25.0, 7, false],
		[-12.2, 4.8, -23.6, 9.8, 16.0, 1, 61.0, 6, true],
		[1.0, 4.5, -24.8, 9.2, 15.2, 1, 10.0, 5, false],
		[13.6, 5.4, -22.8, 10.4, 17.0, 1, 44.0, 6, true],
		[23.8, 5.0, -23.5, 9.8, 15.6, 1, 15.0, 7, false],

		[-19.0, 7.6, -30.5, 13.8, 22.4, 2, 30.0, 7, true],
		[-3.6, 7.0, -32.2, 13.2, 21.0, 2, 8.0, 6, true],
		[12.4, 6.8, -31.8, 13.4, 20.6, 2, 52.0, 6, true],
		[25.6, 7.8, -30.2, 13.6, 22.6, 2, 19.0, 7, true],
	]

	for i in range(peaks.size()):
		var p: Array = peaks[i]
		var px: float = float(p[0])
		var py: float = float(p[1])
		var pz: float = float(p[2])
		var pr: float = float(p[3])
		var ph: float = float(p[4])
		var layer: int = int(p[5])
		var rot_y: float = float(p[6])
		var segs: int = int(p[7])
		var has_snow: bool = bool(p[8])

		var cone := _cylinder_mesh(0.45, pr, ph, segs)
		_add_mesh(
			vista,
			cone,
			_mat_mountains[layer],
			Vector3(px, py, pz),
			Vector3(0.0, rot_y, 0.0),
			"MountainPeak_%d" % i,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		if has_snow:
			var cap_h: float = ph * 0.24
			var cap_r: float = pr * 0.26
			_add_mesh(
				vista,
				_cylinder_mesh(0.42, cap_r, cap_h, segs),
				_mat_snow_cap,
				Vector3(px, py + ph * 0.39, pz),
				Vector3(0.0, rot_y, 0.0),
				"",
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)

	# Slowly drifting low-poly mist clouds woven between temple and mountain layers
	var cloud_specs := [
		[-14.0, 7.6, -15.5, 1.35, 0.32],
		[-4.5, 9.8, -19.8, 1.65, 0.24],
		[6.8, 8.8, -18.2, 1.40, 0.28],
		[16.0, 10.2, -21.0, 1.80, 0.21],
		[-18.5, 11.4, -26.2, 2.00, 0.18],
		[1.5, 12.2, -27.5, 2.25, 0.15],
		[14.0, 11.0, -25.8, 1.90, 0.20],
	]
	var cloud_puff := PS1Materials.make_tapered_limb(1.9, 1.0, 1.35, 0.75, 0.9, 6)
	for i in range(cloud_specs.size()):
		var cs: Array = cloud_specs[i]
		var cloud := Node3D.new()
		cloud.name = "MistCloud_%d" % (i + 1)
		var base_y: float = float(cs[1])
		var base_z: float = float(cs[2])
		var sc: float = float(cs[3])
		cloud.position = Vector3(float(cs[0]), base_y, base_z)
		vista.add_child(cloud)

		var p1 := _add_mesh(cloud, cloud_puff, _mat_cloud, Vector3(-1.35 * sc, -0.1 * sc, 0.0), Vector3.ZERO, "", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		p1.scale = Vector3(1.55 * sc, 0.58 * sc, 0.9 * sc)
		var p2 := _add_mesh(cloud, cloud_puff, _mat_cloud, Vector3(0.0, 0.22 * sc, 0.1 * sc), Vector3.ZERO, "", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		p2.scale = Vector3(2.05 * sc, 0.78 * sc, 1.0 * sc)
		var p3 := _add_mesh(cloud, cloud_puff, _mat_cloud, Vector3(1.45 * sc, -0.06 * sc, -0.1 * sc), Vector3.ZERO, "", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		p3.scale = Vector3(1.45 * sc, 0.54 * sc, 0.85 * sc)

		_clouds.append(cloud)
		_cloud_base_y.append(base_y)
		_cloud_base_z.append(base_z)
		_cloud_speeds.append(float(cs[4]))
		_cloud_offsets.append(float(cs[0]))


func _animate_lanterns() -> void:
	for i in range(_lantern_pivots.size()):
		var phase: float = _lantern_phases[i]
		var sway_z: float = sin(_time * 1.15 + phase) * 0.065 + sin(_time * 0.55 + phase * 1.7) * 0.025
		var sway_x: float = cos(_time * 0.85 + phase * 0.9) * 0.032
		_lantern_pivots[i].rotation = Vector3(sway_x, 0.0, sway_z)


func _animate_braziers() -> void:
	for i in range(_brazier_lights.size()):
		var phase: float = _brazier_phases[i]
		var flicker: float = (
			sin(_time * 6.8 + phase) * 0.16
			+ sin(_time * 11.4 + phase * 2.1) * 0.08
			+ cos(_time * 3.7 + phase * 0.6) * 0.10
		)
		_brazier_lights[i].light_energy = maxf(0.65, _brazier_base_energies[i] + flicker * 0.65)
		var flame_scale_y: float = 1.0 + flicker * 0.24
		var flame_scale_xz: float = 1.0 - flicker * 0.08
		_brazier_embers[i].scale = Vector3(flame_scale_xz, flame_scale_y, flame_scale_xz)
		_brazier_embers[i].position.y = 1.66 + (flame_scale_y - 1.0) * 0.26


func _animate_smoke() -> void:
	for i in range(_smoke_puffs.size()):
		var life: float = fposmod(_time * 0.28 + _smoke_phases[i], 1.0)
		var origin: Vector3 = _smoke_origins[i]
		var drift_x: float = sin(_time * 1.1 + float(i) * 1.7) * (0.14 + life * 0.42) + life * 0.35
		var drift_z: float = cos(_time * 0.85 + float(i) * 1.3) * 0.12
		var puff: MeshInstance3D = _smoke_puffs[i]
		puff.position = Vector3(origin.x + drift_x, origin.y + life * 2.35, origin.z + drift_z)
		var size: float = sin(life * PI) * (0.65 + life * 1.35)
		puff.scale = Vector3.ONE * maxf(0.01, size)
		puff.rotation = Vector3(_time * 0.35 + float(i), _time * 0.28 + float(i), 0.0)


func _animate_petals(delta: float) -> void:
	for i in range(_petals.size()):
		var speed: float = _petal_speeds[i]
		var phase: float = _petal_sway_phases[i]
		var px: float = _petal_base_x[i] + speed * delta * 0.95
		var py: float = _petal_base_y[i] - speed * delta * 0.65
		if py < 0.18:
			py = 5.8 + fmod(float(i) * 0.47, 1.4)
			px = -10.2 + fmod(float(i) * 2.13, 19.5)
		if px > 10.8:
			px = -10.8
		_petal_base_x[i] = px
		_petal_base_y[i] = py

		var sway_x: float = sin(_time * 1.4 + phase) * 0.22
		var sway_z: float = cos(_time * 1.1 + phase * 0.8) * 0.16
		var petal: MeshInstance3D = _petals[i]
		petal.position = Vector3(px + sway_x, py, _petal_base_z[i] + sway_z)
		var ts: Vector3 = _petal_tumble_speeds[i]
		petal.rotation += ts * delta


func _animate_clouds(delta: float) -> void:
	for i in range(_clouds.size()):
		var x: float = _cloud_offsets[i] + _cloud_speeds[i] * delta
		if x > 28.0:
			x = -28.0
		_cloud_offsets[i] = x
		var bob_y: float = _cloud_base_y[i] + sin(_time * 0.22 + float(i) * 1.1) * 0.22
		_clouds[i].position = Vector3(x, bob_y, _cloud_base_z[i])
