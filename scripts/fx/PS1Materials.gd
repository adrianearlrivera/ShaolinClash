class_name PS1Materials
extends RefCounted

## Procedural PS2-era material, smooth 128x128 bilinear texture cache, and tapered low-poly mesh builder.

const SHADER_PATH: String = "res://shaders/ps1_surface.gdshader"
const TEX_SIZE: int = 128

static var _shader: Shader = null
static var _tex_cache: Dictionary = {}


static func make_ps1_material(
	tint: Color,
	pattern: String = "cloth",
	uv_scale: Vector2 = Vector2.ONE,
	emission: Color = Color.BLACK,
	emission_energy: float = 0.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_shader()
	mat.set_shader_parameter("albedo_color", tint)
	mat.set_shader_parameter("uv_scale", uv_scale)
	mat.set_shader_parameter("emission_color", emission)
	mat.set_shader_parameter("emission_energy", emission_energy)

	var key: String = pattern.to_lower()
	match key:
		"metal":
			mat.set_shader_parameter("roughness_value", 0.28)
			mat.set_shader_parameter("metallic_value", 0.78)
			mat.set_shader_parameter("rim_strength", 0.35)
		"skin":
			mat.set_shader_parameter("roughness_value", 0.58)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.26)
		"cloth":
			mat.set_shader_parameter("roughness_value", 0.80)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.18)
		"wood":
			mat.set_shader_parameter("roughness_value", 0.62)
			mat.set_shader_parameter("metallic_value", 0.05)
			mat.set_shader_parameter("rim_strength", 0.16)
		"stone":
			mat.set_shader_parameter("roughness_value", 0.84)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.12)
		"foliage":
			mat.set_shader_parameter("roughness_value", 0.76)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.20)
		_:
			mat.set_shader_parameter("roughness_value", 0.68)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.22)

	if key.is_empty() or key == "solid" or key == "none":
		mat.set_shader_parameter("use_texture", false)
	else:
		mat.set_shader_parameter("use_texture", true)
		mat.set_shader_parameter("albedo_tex", _get_pattern_texture(key))
	return mat


static func make_tapered_limb(
	bottom_w: float,
	bottom_d: float,
	top_w: float,
	top_d: float,
	height: float,
	sides: int = 8
) -> ArrayMesh:
	var segs: int = maxi(sides, 3)
	var hh: float = height * 0.5
	var b_rx: float = bottom_w * 0.5
	var b_rz: float = bottom_d * 0.5
	var t_rx: float = top_w * 0.5
	var t_rz: float = top_d * 0.5

	var bot_ring: PackedVector3Array = PackedVector3Array()
	var top_ring: PackedVector3Array = PackedVector3Array()
	bot_ring.resize(segs)
	top_ring.resize(segs)

	for i in range(segs):
		var angle: float = TAU * float(i) / float(segs)
		var ca: float = cos(angle)
		var sa: float = sin(angle)
		bot_ring[i] = Vector3(ca * b_rx, -hh, sa * b_rz)
		top_ring[i] = Vector3(ca * t_rx, hh, sa * t_rz)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Smooth Gouraud side walls (group 0 shares vertex normals across adjacent facets)
	st.set_smooth_group(0)
	for i in range(segs):
		var next_i: int = (i + 1) % segs
		var b0: Vector3 = bot_ring[i]
		var b1: Vector3 = bot_ring[next_i]
		var t0: Vector3 = top_ring[i]
		var t1: Vector3 = top_ring[next_i]

		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)

		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(b0)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(b1)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(t0)

		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(t0)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(b1)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(t1)

	# Flat caps (-1 disables smoothing across cap rims)
	st.set_smooth_group(-1)
	# Top cap (+Y normal, clockwise from above)
	var top_center := Vector3(0.0, hh, 0.0)
	for i in range(segs):
		var next_i: int = (i + 1) % segs
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(next_i) / float(segs)

		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(top_center)
		st.set_uv(Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0)))
		st.add_vertex(top_ring[i])
		st.set_uv(Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1)))
		st.add_vertex(top_ring[next_i])

	# Bottom cap (-Y normal, clockwise from below)
	var bot_center := Vector3(0.0, -hh, 0.0)
	for i in range(segs):
		var next_i: int = (i + 1) % segs
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(next_i) / float(segs)

		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(bot_center)
		st.set_uv(Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1)))
		st.add_vertex(bot_ring[next_i])
		st.set_uv(Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0)))
		st.add_vertex(bot_ring[i])

	st.generate_normals()
	return st.commit()


static func _get_shader() -> Shader:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	return _shader


static func _get_pattern_texture(pattern: String) -> ImageTexture:
	if _tex_cache.has(pattern):
		return _tex_cache[pattern] as ImageTexture

	var img := Image.create_empty(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	match pattern:
		"cloth":
			_fill_cloth(img)
		"skin":
			_fill_skin(img)
		"stone":
			_fill_stone(img)
		"wood":
			_fill_wood(img)
		"metal":
			_fill_metal(img)
		"foliage":
			_fill_foliage(img)
		_:
			_fill_cloth(img)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[pattern] = tex
	return tex


static func _hash01(x: int, y: int, seed_val: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0


static func _fill_cloth(img: Image) -> void:
	for y in range(TEX_SIZE):
		var vy: float = float(y) / float(TEX_SIZE)
		for x in range(TEX_SIZE):
			var vx: float = float(x) / float(TEX_SIZE)
			# Smooth PS2-era woven cloth with subtle painterly drape folds
			var drape: float = sin(vx * TAU * 2.0 + sin(vy * TAU) * 0.45) * 0.060
			var cross_fold: float = cos(vy * TAU * 2.0 - vx * TAU * 0.5) * 0.032
			var hem_grad: float = -0.050 * (vy - 0.5)
			var warp: float = sin(vx * TAU * 32.0) * 0.014
			var weft: float = sin(vy * TAU * 32.0) * 0.012
			var weave: float = (warp + weft) * 0.5 + (0.008 if ((x + y) & 1) == 0 else -0.008)
			var brush: float = (_hash01(x >> 3, y >> 3, 11) - 0.5) * 0.028
			var fine: float = (_hash01(x >> 1, y >> 1, 19) - 0.5) * 0.016
			var v: float = clampf(0.90 + drape + cross_fold + hem_grad + weave + brush + fine, 0.72, 1.0)
			img.set_pixel(x, y, Color(v, v * 0.99, v * 0.96, 1.0))


static func _fill_skin(img: Image) -> void:
	for y in range(TEX_SIZE):
		var vy: float = float(y) / float(TEX_SIZE)
		for x in range(TEX_SIZE):
			var vx: float = float(x) / float(TEX_SIZE)
			# Smooth PS2 skin tone variation and subtle warm muscle highlight
			var muscle: float = sin(vx * TAU) * 0.042 + cos(vy * TAU - 0.6) * 0.036
			var ridge: float = sin(vx * TAU * 2.0 + vy * TAU * 0.5) * 0.016
			var soften: float = (_hash01(x >> 3, y >> 3, 37) - 0.5) * 0.020
			var pore: float = (_hash01(x >> 1, y >> 1, 43) - 0.5) * 0.010
			var v: float = clampf(0.93 + muscle + ridge + soften + pore, 0.78, 1.0)
			var warm: float = sin(vy * TAU) * 0.018
			img.set_pixel(x, y, Color(
				clampf(v + warm * 0.85, 0.0, 1.0),
				clampf(v * 0.975, 0.0, 1.0),
				clampf(v * 0.932 - warm * 0.6, 0.0, 1.0),
				1.0
			))


static func _fill_stone(img: Image) -> void:
	var course_h: int = TEX_SIZE / 2
	var slab_w: int = TEX_SIZE / 2
	for y in range(TEX_SIZE):
		var course: int = y / course_h
		var offset_x: int = (slab_w / 2) if (course & 1) == 1 else 0
		var ly: int = y % course_h
		for x in range(TEX_SIZE):
			var sx: int = (x + offset_x) % TEX_SIZE
			var lx: int = sx % slab_w
			var slab_id: int = (course * 7 + (sx / slab_w) * 13)
			var slab_tone: float = (_hash01(slab_id, course, 101) - 0.5) * 0.075

			# Smooth weathered carved stone mottling & fine mineral grain
			var broad: float = (_hash01(x >> 4, y >> 4, 113) - 0.5) * 0.085
			var mid: float = (_hash01(x >> 3, y >> 3, 107) - 0.5) * 0.055
			var detail: float = (_hash01(x >> 1, y >> 1, 121) - 0.5) * 0.032
			var fine: float = (_hash01(x, y, 127) - 0.5) * 0.022
			var weather: float = cos(float(y) * TAU / float(course_h)) * 0.024
			var v: float = 0.74 + slab_tone + broad + mid + detail + fine + weather

			# Subtle mortar seams between carved temple slabs
			if ly <= 1 or lx <= 1:
				var seam_blend: float = 0.44 + (_hash01(x >> 1, y >> 1, 131) - 0.5) * 0.04
				v = seam_blend if (ly == 0 or lx == 0) else lerpf(seam_blend, v, 0.45)
			# Soft warm light-catching bevel on top/left edges
			elif ly <= 3 or lx <= 3:
				v += 0.068
			# Gentle shadow edge on bottom/right seams
			elif ly >= course_h - 2 or lx >= slab_w - 2:
				v -= 0.048

			v = clampf(v, 0.36, 0.96)
			# Subtle warm sandstone tint to catch overhead golden lighting
			img.set_pixel(x, y, Color(
				clampf(v * 1.01, 0.0, 1.0),
				clampf(v * 0.985, 0.0, 1.0),
				clampf(v * 0.945, 0.0, 1.0),
				1.0
			))


static func _fill_wood(img: Image) -> void:
	var plank_h: int = TEX_SIZE / 4
	var wrap_mask: int = TEX_SIZE - 1
	for y in range(TEX_SIZE):
		var plank_id: int = y / plank_h
		var ly: int = y % plank_h
		var plank_shift: float = (_hash01(plank_id, 3, 211) - 0.5) * 0.13
		for x in range(TEX_SIZE):
			var wave: float = sin(float(x) * TAU / float(TEX_SIZE) + float(plank_id) * 1.9) * 3.0
			var grain_coord: int = int(floor(float(y) + wave)) & wrap_mask
			var ring: float = sin(float(grain_coord) * 0.62 + float(plank_id) * 2.3) * 0.075
			var streak: float = (_hash01(x >> 3, y >> 1, 223) - 0.5) * 0.11
			var fiber: float = sin(float(y) * 0.9 + wave * 0.4) * 0.025
			var grit: float = (_hash01(x, y, 229) - 0.5) * 0.055
			var v: float = 0.72 + plank_shift + ring + streak + fiber + grit

			# Plank seams with subtle rounded bevel
			if ly == 0:
				v = 0.30 + (_hash01(x >> 1, y, 239) - 0.5) * 0.06
			elif ly == 1 or ly == 2:
				v += 0.085
			elif ly >= plank_h - 2:
				v -= 0.075

			# Vertical plank butt joint
			var joint_x: int = (plank_id * 57 + 34) % TEX_SIZE
			if x == joint_x or x == (joint_x + 1) % TEX_SIZE:
				v *= 0.48

			# Subtle wood knot
			var kx: int = x - ((plank_id * 45 + 19) % TEX_SIZE)
			var ky: int = ly - (plank_h / 2)
			var knot_d2: int = kx * kx + ky * ky * 3
			if knot_d2 <= 24:
				v *= 0.64 if knot_d2 <= 10 else 0.82

			v = clampf(v, 0.22, 0.98)
			img.set_pixel(x, y, Color(
				clampf(v * 1.03, 0.0, 1.0),
				clampf(v * 0.95, 0.0, 1.0),
				clampf(v * 0.84, 0.0, 1.0),
				1.0
			))


static func _fill_metal(img: Image) -> void:
	for y in range(TEX_SIZE):
		var vy: float = float(y) / float(TEX_SIZE)
		for x in range(TEX_SIZE):
			var vx: float = float(x) / float(TEX_SIZE)
			# Fine brushed bronze/gold sheen with subtle anisotropic sweep
			var sheen: float = sin((vx + vy * 0.4) * TAU * 2.0) * 0.055
			var brush: float = (_hash01((x + y) % TEX_SIZE, y >> 1, 307) - 0.5) * 0.11
			var micro: float = sin(vy * TAU * 24.0 + sin(vx * TAU * 2.0) * 0.6) * 0.024
			var dimple: float = (_hash01(x >> 3, y >> 3, 313) - 0.5) * 0.10
			var fine: float = (_hash01(x, y, 331) - 0.5) * 0.045
			var v: float = 0.72 + sheen + brush + micro + dimple + fine

			# Soft hammered highlights
			if _hash01(x >> 1, y >> 1, 347) > 0.965:
				v = minf(v + 0.18, 0.98)
			# Subtle tarnished wear
			elif _hash01(x >> 1, y >> 1, 353) < 0.06:
				v *= 0.72

			v = clampf(v, 0.28, 1.0)
			img.set_pixel(x, y, Color(v * 0.99, v * 0.98, v * 0.96, 1.0))


static func _fill_foliage(img: Image) -> void:
	for y in range(TEX_SIZE):
		for x in range(TEX_SIZE):
			var canopy: float = _hash01(x >> 4, y >> 4, 389)
			var cluster: float = _hash01(x >> 3, y >> 3, 401)
			var sub: float = _hash01(x >> 2, y >> 2, 419)
			var leaf: float = _hash01(x >> 1, y >> 1, 427)
			var fine: float = _hash01(x, y, 433)
			var v: float = 0.42 + canopy * 0.16 + cluster * 0.20 + sub * 0.14 + leaf * 0.08 + (fine - 0.5) * 0.07

			# Soft shadow gaps between layered leaf clusters
			if cluster < 0.24 and sub < 0.55:
				v *= 0.54
			# Sunlit leaf tips
			elif cluster > 0.76 and sub > 0.56:
				v = minf(v + 0.16, 0.98)

			v = clampf(v, 0.20, 0.98)
			img.set_pixel(x, y, Color(v * 0.92, v, v * 0.88, 1.0))
