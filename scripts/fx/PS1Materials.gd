class_name PS1Materials
extends RefCounted

## Procedural PS1-era material, gritty 64x64 pixel texture cache, and faceted low-poly mesh builder.

const SHADER_PATH: String = "res://shaders/ps1_surface.gdshader"
const TEX_SIZE: int = 64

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
	sides: int = 6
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
	st.set_smooth_group(-1)

	# Side facets (clockwise winding for Godot 4 front faces)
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
		for x in range(TEX_SIZE):
			var weave: float = 0.05 if ((x + y) & 1) == 0 else -0.04
			var warp: float = 0.025 if (x % 4) == 0 else 0.0
			var weft: float = -0.025 if (y % 4) == 0 else 0.0
			var fold: float = sin(float(x) * TAU / 32.0 + float(y) * TAU / 64.0) * 0.075
			var grit: float = (_hash01(x, y, 11) - 0.5) * 0.14
			var v: float = clampf(0.84 + weave + warp + weft + fold + grit, 0.50, 1.0)
			var speck: float = _hash01(x, y, 29)
			if speck < 0.045:
				v *= 0.72
			img.set_pixel(x, y, Color(v, v * 0.99, v * 0.96, 1.0))


static func _fill_skin(img: Image) -> void:
	for y in range(TEX_SIZE):
		for x in range(TEX_SIZE):
			var coarse: float = (_hash01(x >> 1, y >> 1, 37) - 0.5) * 0.08
			var fine: float = (_hash01(x, y, 53) - 0.5) * 0.07
			var contour: float = sin(float(x) * TAU / 64.0) * 0.04 + cos(float(y) * TAU / 64.0) * 0.03
			var v: float = clampf(0.90 + coarse + fine + contour, 0.68, 1.0)
			var warm: float = (_hash01(x, y, 71) - 0.5) * 0.04
			img.set_pixel(x, y, Color(
				clampf(v + warm * 0.6, 0.0, 1.0),
				clampf(v * 0.97, 0.0, 1.0),
				clampf(v * 0.92 - warm * 0.5, 0.0, 1.0),
				1.0
			))


static func _fill_stone(img: Image) -> void:
	var course_h: int = 16
	var brick_w: int = 32
	for y in range(TEX_SIZE):
		var course: int = y / course_h
		var offset_x: int = (brick_w / 2) if (course & 1) == 1 else 0
		var ly: int = y % course_h
		for x in range(TEX_SIZE):
			var sx: int = (x + offset_x) % TEX_SIZE
			var lx: int = sx % brick_w
			var brick_id: int = (course * 7 + (sx / brick_w) * 13)
			var brick_tone: float = (_hash01(brick_id, course, 101) - 0.5) * 0.16

			var grit: float = (_hash01(x, y, 107) - 0.5) * 0.18
			var blotch: float = (_hash01(x >> 2, y >> 2, 113) - 0.5) * 0.16
			var v: float = 0.64 + brick_tone + grit + blotch

			# Mortar seams
			if ly == 0 or lx == 0:
				v = 0.24 + (_hash01(x, y, 131) - 0.5) * 0.10
			# Bright beveled top/left stone edge
			elif ly == 1 or lx == 1:
				v += 0.14
			# Darkened bottom/right overhang edge
			elif ly == course_h - 1 or lx == brick_w - 1:
				v -= 0.12

			# Gritty cracks
			var crack_band: int = (x + (y >> 1) + brick_id * 3) % 23
			if crack_band == 0 and _hash01(x, y, 149) < 0.55 and ly > 2 and ly < course_h - 2:
				v *= 0.50

			# Dark grime near mortar lines
			if ly <= 2 or ly >= course_h - 2:
				if _hash01(x, y, 163) < 0.35:
					v *= 0.72

			v = clampf(v, 0.16, 0.98)
			img.set_pixel(x, y, Color(v * 0.98, v * 0.97, v, 1.0))


static func _fill_wood(img: Image) -> void:
	var plank_h: int = 16
	for y in range(TEX_SIZE):
		var plank_id: int = y / plank_h
		var ly: int = y % plank_h
		var plank_shift: float = (_hash01(plank_id, 3, 211) - 0.5) * 0.14
		for x in range(TEX_SIZE):
			var wave: float = sin(float(x) * TAU / 64.0 + float(plank_id) * 1.9) * 1.6
			var grain_coord: int = int(floor(float(y) + wave)) & 63
			var ring: float = sin(float(grain_coord) * 1.15 + float(plank_id) * 2.3) * 0.08
			var streak: float = (_hash01(x >> 2, y, 223) - 0.5) * 0.14
			var grit: float = (_hash01(x, y, 229) - 0.5) * 0.09
			var v: float = 0.72 + plank_shift + ring + streak + grit

			# Plank seams
			if ly == 0:
				v = 0.28 + (_hash01(x, y, 239) - 0.5) * 0.08
			elif ly == 1:
				v += 0.10
			elif ly == plank_h - 1:
				v -= 0.10

			# Vertical plank butt joint
			var joint_x: int = (plank_id * 29 + 17) % TEX_SIZE
			if x == joint_x:
				v *= 0.45

			# Subtle knot speck
			var kx: int = (x - ((plank_id * 23 + 9) % TEX_SIZE))
			var ky: int = ly - 8
			if kx * kx + ky * ky * 3 <= 7:
				v *= 0.62

			v = clampf(v, 0.20, 0.98)
			img.set_pixel(x, y, Color(
				clampf(v * 1.03, 0.0, 1.0),
				clampf(v * 0.95, 0.0, 1.0),
				clampf(v * 0.84, 0.0, 1.0),
				1.0
			))


static func _fill_metal(img: Image) -> void:
	for y in range(TEX_SIZE):
		for x in range(TEX_SIZE):
			var brush: float = (_hash01((x + y) % TEX_SIZE, (y * 2) % TEX_SIZE, 307) - 0.5) * 0.16
			var dimple: float = (_hash01(x >> 2, y >> 2, 313) - 0.5) * 0.18
			var fine: float = (_hash01(x, y, 331) - 0.5) * 0.10
			var v: float = 0.68 + brush + dimple + fine

			# Bright hammered edge glint specks
			if _hash01(x, y, 347) > 0.955:
				v = 0.98
			# Tarnished dark pits
			elif _hash01(x, y, 353) < 0.08:
				v *= 0.56

			v = clampf(v, 0.24, 1.0)
			img.set_pixel(x, y, Color(v * 0.97, v * 0.98, v, 1.0))


static func _fill_foliage(img: Image) -> void:
	for y in range(TEX_SIZE):
		for x in range(TEX_SIZE):
			var cluster: float = _hash01(x >> 2, y >> 2, 401)
			var sub: float = _hash01(x >> 1, y >> 1, 419)
			var fine: float = _hash01(x, y, 433)
			var v: float = 0.42 + cluster * 0.34 + sub * 0.18 + (fine - 0.5) * 0.14

			# Deep shadow gaps between chunky pixel leaf clusters
			if cluster < 0.24 and sub < 0.55:
				v *= 0.48
			# Crisp bright pixel leaf tips
			elif cluster > 0.78 and sub > 0.58:
				v = minf(v + 0.18, 0.98)

			v = clampf(v, 0.18, 0.98)
			img.set_pixel(x, y, Color(v * 0.92, v, v * 0.88, 1.0))
