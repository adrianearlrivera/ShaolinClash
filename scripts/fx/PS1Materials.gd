class_name PS1Materials
extends RefCounted

## Procedural Shenmue II (Dreamcast/Xbox) grounded material, 256x256 albedo + normal-map cache, and tapered mesh builder.

const SHADER_PATH: String = "res://shaders/ps1_surface.gdshader"
const TEX_SIZE: int = 256

static var _shader: Shader = null
static var _tex_cache: Dictionary = {}
static var _norm_cache: Dictionary = {}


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
	var norm_strength: float = 0.45
	match key:
		"stone":
			mat.set_shader_parameter("roughness_value", 0.90)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.03)
			norm_strength = 0.85
		"cloth":
			mat.set_shader_parameter("roughness_value", 0.92)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.03)
			norm_strength = 0.45
		"wood":
			mat.set_shader_parameter("roughness_value", 0.74)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.03)
			norm_strength = 0.65
		"metal":
			mat.set_shader_parameter("roughness_value", 0.48)
			mat.set_shader_parameter("metallic_value", 0.55)
			mat.set_shader_parameter("rim_strength", 0.03)
			norm_strength = 0.50
		"skin":
			mat.set_shader_parameter("roughness_value", 0.68)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.03)
			norm_strength = 0.18
		"foliage":
			mat.set_shader_parameter("roughness_value", 0.82)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.03)
			norm_strength = 0.55
		_:
			mat.set_shader_parameter("roughness_value", 0.84)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.03)
			norm_strength = 0.45

	if key.is_empty() or key == "solid" or key == "none":
		mat.set_shader_parameter("use_texture", false)
		mat.set_shader_parameter("use_normal_map", false)
	else:
		mat.set_shader_parameter("use_texture", true)
		mat.set_shader_parameter("albedo_tex", _get_pattern_texture(key))
		mat.set_shader_parameter("use_normal_map", true)
		mat.set_shader_parameter("normal_tex", _get_pattern_normal(key))
		mat.set_shader_parameter("normal_strength", norm_strength)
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
	_ensure_pattern_cached(pattern)
	return _tex_cache[pattern] as ImageTexture


static func _get_pattern_normal(pattern: String) -> ImageTexture:
	_ensure_pattern_cached(pattern)
	return _norm_cache[pattern] as ImageTexture


static func _ensure_pattern_cached(pattern: String) -> void:
	if _tex_cache.has(pattern) and _norm_cache.has(pattern):
		return

	var img := Image.create_empty(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(TEX_SIZE * TEX_SIZE)
	var bump_scale: float = 2.4

	match pattern:
		"cloth":
			_fill_cloth(img, heights)
			bump_scale = 2.2
		"skin":
			_fill_skin(img, heights)
			bump_scale = 0.85
		"stone":
			_fill_stone(img, heights)
			bump_scale = 3.8
		"wood":
			_fill_wood(img, heights)
			bump_scale = 2.8
		"metal":
			_fill_metal(img, heights)
			bump_scale = 2.1
		"foliage":
			_fill_foliage(img, heights)
			bump_scale = 2.6
		_:
			_fill_cloth(img, heights)
			bump_scale = 2.0

	var norm_img := _build_normal_map_from_height(heights, bump_scale)
	img.generate_mipmaps()
	norm_img.generate_mipmaps()
	_tex_cache[pattern] = ImageTexture.create_from_image(img)
	_norm_cache[pattern] = ImageTexture.create_from_image(norm_img)


static func _build_normal_map_from_height(heights: PackedFloat32Array, bump_scale: float) -> Image:
	var norm_img := Image.create_empty(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var mask: int = TEX_SIZE - 1
	for y in range(TEX_SIZE):
		var ym1: int = ((y - 1) & mask) * TEX_SIZE
		var y0: int = y * TEX_SIZE
		var yp1: int = ((y + 1) & mask) * TEX_SIZE
		for x in range(TEX_SIZE):
			var xm1: int = (x - 1) & mask
			var xp1: int = (x + 1) & mask

			var tl: float = heights[ym1 + xm1]
			var t: float = heights[ym1 + x]
			var tr: float = heights[ym1 + xp1]
			var l: float = heights[y0 + xm1]
			var r: float = heights[y0 + xp1]
			var bl: float = heights[yp1 + xm1]
			var b: float = heights[yp1 + x]
			var br: float = heights[yp1 + xp1]

			var gx: float = (tr + 2.0 * r + br) - (tl + 2.0 * l + bl)
			var gy: float = (bl + 2.0 * b + br) - (tl + 2.0 * t + tr)

			var nx: float = -gx * bump_scale
			var ny: float = gy * bump_scale
			var nz: float = 1.0
			var inv_len: float = 1.0 / sqrt(nx * nx + ny * ny + nz * nz)
			norm_img.set_pixel(x, y, Color(
				nx * inv_len * 0.5 + 0.5,
				ny * inv_len * 0.5 + 0.5,
				nz * inv_len * 0.5 + 0.5,
				1.0
			))
	return norm_img


static func _hash01(x: int, y: int, seed_val: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0


static func _fill_cloth(img: Image, heights: PackedFloat32Array) -> void:
	# Fine perpendicular woven cotton/linen warp-and-weft with subtle creasing & slight wear
	for y in range(TEX_SIZE):
		var vy: float = float(y) / float(TEX_SIZE)
		var row_off: int = y * TEX_SIZE
		var weft_slub: float = (_hash01(y >> 1, 7, 17) - 0.5) * 0.032
		var weft_thread: float = sin(vy * TAU * 64.0)
		for x in range(TEX_SIZE):
			var vx: float = float(x) / float(TEX_SIZE)
			var warp_slub: float = (_hash01(x >> 1, 3, 13) - 0.5) * 0.030
			var warp_thread: float = sin(vx * TAU * 64.0)

			# Over/under basket weave height modulation
			var over_under: float = 1.0 if (((x >> 1) + (y >> 1)) & 1) == 0 else -1.0
			var weave_h: float = (warp_thread * 0.28 + weft_thread * 0.28) * 0.5 + over_under * 0.09

			# Natural fabric creasing and gentle wear mottling
			var crease_a: float = sin(vx * TAU * 2.0 + sin(vy * TAU * 2.0) * 0.35) * 0.048
			var crease_b: float = cos(vy * TAU * 3.0 - vx * TAU * 1.0) * 0.026
			var wear_broad: float = (_hash01(x >> 4, y >> 4, 23) - 0.5) * 0.042
			var wear_mid: float = (_hash01(x >> 2, y >> 2, 29) - 0.5) * 0.024
			var fiber: float = (_hash01(x, y, 31) - 0.5) * 0.020

			var h: float = 0.5 + weave_h * 0.55 + crease_a * 0.45 + crease_b * 0.35 + wear_mid * 0.4
			heights[row_off + x] = clampf(h, 0.0, 1.0)

			var v: float = clampf(0.86 + weave_h * 0.065 + warp_slub + weft_slub + crease_a + crease_b + wear_broad + wear_mid + fiber, 0.64, 0.96)
			img.set_pixel(x, y, Color(v * 0.99, v * 0.985, v * 0.965, 1.0))


static func _fill_skin(img: Image, heights: PackedFloat32Array) -> void:
	# Subtle organic skin pore micro-texture & warm-neutral tonal variation
	for y in range(TEX_SIZE):
		var vy: float = float(y) / float(TEX_SIZE)
		var row_off: int = y * TEX_SIZE
		for x in range(TEX_SIZE):
			var vx: float = float(x) / float(TEX_SIZE)
			var broad: float = (_hash01(x >> 4, y >> 4, 41) - 0.5) * 0.032
			var mid: float = (_hash01(x >> 3, y >> 3, 47) - 0.5) * 0.022
			var undertone: float = sin(vx * TAU + cos(vy * TAU) * 0.5) * 0.018
			var fine_cell: float = sin(vx * TAU * 20.0 + sin(vy * TAU * 18.0) * 0.6) * sin(vy * TAU * 20.0) * 0.012
			var pore_raw: float = _hash01(x >> 1, y >> 1, 53)
			var pore: float = -0.022 if pore_raw > 0.93 else (pore_raw - 0.5) * 0.014
			var grain: float = (_hash01(x, y, 59) - 0.5) * 0.010

			heights[row_off + x] = clampf(0.5 + fine_cell * 2.2 + pore * 2.8 + mid * 0.6, 0.0, 1.0)

			var v: float = clampf(0.90 + broad + mid + undertone + pore * 0.65 + grain, 0.76, 0.98)
			var r_shift: float = (_hash01(x >> 3, y >> 3, 61) - 0.5) * 0.022
			img.set_pixel(x, y, Color(
				clampf(v * 1.00 + r_shift, 0.0, 1.0),
				clampf(v * 0.97 - r_shift * 0.25, 0.0, 1.0),
				clampf(v * 0.93 - r_shift * 0.45, 0.0, 1.0),
				1.0
			))


static func _fill_stone(img: Image, heights: PackedFloat32Array) -> void:
	# Irregular carved limestone blocks with deep mortar joints, chipped edges, damp moss & vertical rainwater grime
	var course_h: int = TEX_SIZE / 4 # 64px courses
	var mask: int = TEX_SIZE - 1
	for y in range(TEX_SIZE):
		var course: int = y / course_h
		var ly_raw: int = y % course_h
		var row_off: int = y * TEX_SIZE
		var slab_w: int = 86 if (course & 1) == 0 else 64
		var offset_x: int = int(_hash01(course, 17, 103) * float(slab_w))
		var damp_bottom: float = clampf(float(ly_raw) / float(course_h), 0.0, 1.0)

		for x in range(TEX_SIZE):
			# Subtle irregular wobble on joints so blocks feel hand-dressed
			var joint_jit_y: int = int((_hash01(x >> 3, course, 107) - 0.5) * 3.0)
			var ly: int = (ly_raw + joint_jit_y + course_h) % course_h

			var sx: int = (x + offset_x) & mask
			var slab_idx: int = sx / slab_w
			var lx_raw: int = sx % slab_w
			var joint_jit_x: int = int((_hash01(y >> 3, slab_idx + course * 11, 109) - 0.5) * 3.0)
			var lx: int = (lx_raw + joint_jit_x + slab_w) % slab_w

			var slab_id: int = course * 13 + slab_idx * 7
			var slab_tone: float = (_hash01(slab_id, course, 113) - 0.5) * 0.11

			# Layered limestone mottling and fine mineral aggregate
			var broad: float = (_hash01(x >> 4, y >> 4, 127) - 0.5) * 0.10
			var mid: float = (_hash01(x >> 3, y >> 3, 131) - 0.5) * 0.065
			var detail: float = (_hash01(x >> 2, y >> 2, 137) - 0.5) * 0.042
			var grit: float = (_hash01(x >> 1, y >> 1, 139) - 0.5) * 0.028
			var fine: float = (_hash01(x, y, 149) - 0.5) * 0.022

			# Vertical rainwater grime streaks
			var streak_n: float = _hash01(x >> 2, 19, 151) * 0.65 + _hash01(x >> 1, 23, 157) * 0.35
			var streak_fade: float = sin(float(y) * TAU / float(TEX_SIZE) * 2.0 + float(x) * 0.07) * 0.5 + 0.5
			var grime: float = 0.0
			if streak_n > 0.62:
				grime = (streak_n - 0.62) * 0.32 * (0.45 + streak_fade * 0.55)

			var v: float = 0.66 + slab_tone + broad + mid + detail + grit + fine - grime
			var h: float = 0.68 + mid * 0.65 + detail * 0.9 + grit * 0.7 + fine * 0.5

			# Deep mortar joints & chipped block edges
			var dist_y: int = mini(ly, course_h - 1 - ly)
			var dist_x: int = mini(lx, slab_w - 1 - lx)
			var edge_dist: int = mini(dist_y, dist_x)
			var moss: float = 0.0

			if edge_dist <= 2:
				# Deep recessed mortar seam
				var mortar_rough: float = (_hash01(x >> 1, y >> 1, 163) - 0.5) * 0.06
				v = 0.28 + mortar_rough
				h = 0.14 + mortar_rough * 0.8
				moss = clampf((_hash01(x >> 2, y >> 2, 167) - 0.42) * 1.4, 0.0, 0.55)
			elif edge_dist <= 5:
				# Chipped weathered bevel around stone perimeter
				var chip_n: float = _hash01(x >> 1, y >> 1, 173)
				var is_top_left: bool = (ly < 6 or lx < 6)
				if chip_n < 0.28:
					v -= 0.11
					h -= 0.18
				elif is_top_left:
					v += 0.045
					h += 0.06
				else:
					v -= 0.04
					h -= 0.05
				moss = clampf((_hash01(x >> 2, y >> 2, 179) - 0.58) * (0.7 + damp_bottom * 0.6), 0.0, 0.40)

			# Subtle damp moss patches along lower portions of stone
			var moss_patch: float = _hash01(x >> 3, y >> 3, 181)
			if damp_bottom > 0.68 and moss_patch > 0.72:
				moss = maxf(moss, (moss_patch - 0.72) * 1.15)

			heights[row_off + x] = clampf(h, 0.0, 1.0)
			v = clampf(v, 0.20, 0.90)

			# Cool-warm weathered limestone base blended subtly with dark damp moss
			var cr: float = v * 0.98
			var cg: float = v * 0.97
			var cb: float = v * 0.93
			if moss > 0.001:
				cr = lerpf(cr, v * 0.62, moss)
				cg = lerpf(cg, v * 0.76, moss)
				cb = lerpf(cb, v * 0.56, moss)
			img.set_pixel(x, y, Color(clampf(cr, 0.0, 1.0), clampf(cg, 0.0, 1.0), clampf(cb, 0.0, 1.0), 1.0))


static func _fill_wood(img: Image, heights: PackedFloat32Array) -> void:
	# Fine vertical cedar / aged lacquer wood grain with organic knots & dark joint wear
	var plank_w: int = TEX_SIZE / 4 # 64px vertical planks
	for y in range(TEX_SIZE):
		var vy: float = float(y) / float(TEX_SIZE)
		var row_off: int = y * TEX_SIZE
		for x in range(TEX_SIZE):
			var plank_id: int = x / plank_w
			var lx: int = x % plank_w
			var plank_shift: float = (_hash01(plank_id, 5, 211) - 0.5) * 0.12

			# Organic vertical grain flow with subtle sine wobble
			var wobble: float = sin(vy * TAU * 2.0 + float(plank_id) * 1.7) * 3.5 + sin(vy * TAU * 5.0 + float(x) * 0.06) * 1.4
			var kx: int = lx - (plank_w / 2 + int((_hash01(plank_id, 11, 223) - 0.5) * 18.0))
			var ky: int = y - ((plank_id * 71 + 48) % TEX_SIZE)
			var knot_d2: float = float(kx * kx * 3 + ky * ky)
			var knot_warp: float = 0.0
			if knot_d2 < 320.0:
				knot_warp = (1.0 - knot_d2 / 320.0) * 8.5

			var gx: float = float(lx) + wobble + knot_warp
			var ring: float = sin(gx * 0.55 + float(plank_id) * 2.1) * 0.062
			var fine_ring: float = sin(gx * 1.65 + wobble * 0.4) * 0.026
			var streak: float = (_hash01(x >> 1, y >> 4, 227) - 0.5) * 0.095
			var fiber: float = (_hash01(x, y >> 2, 229) - 0.5) * 0.036
			var grit: float = (_hash01(x, y, 233) - 0.5) * 0.018

			var v: float = 0.62 + plank_shift + ring + fine_ring + streak + fiber + grit
			var h: float = 0.58 + ring * 1.5 + fine_ring * 1.8 + fiber * 1.2 + grit * 0.4

			# Dark wood knot core
			if knot_d2 <= 64.0:
				var kt: float = clampf(knot_d2 / 64.0, 0.0, 1.0)
				v *= lerpf(0.42, 0.90, kt)
				h -= (1.0 - kt) * 0.22

			# Aged plank vertical seams with worn bevel
			var edge_x: int = mini(lx, plank_w - 1 - lx)
			if edge_x == 0:
				v = 0.20 + (_hash01(x, y >> 1, 239) - 0.5) * 0.05
				h = 0.14
			elif edge_x == 1:
				v *= 0.68
				h = 0.32
			elif edge_x == 2:
				v += 0.03
				h += 0.05

			# Horizontal butt joint seam
			var joint_y: int = (plank_id * 89 + 64) % TEX_SIZE
			if y == joint_y or y == (joint_y + 1) % TEX_SIZE:
				v *= 0.46
				h = 0.18

			heights[row_off + x] = clampf(h, 0.0, 1.0)
			v = clampf(v, 0.18, 0.88)
			img.set_pixel(x, y, Color(
				clampf(v * 1.04, 0.0, 1.0),
				clampf(v * 0.92, 0.0, 1.0),
				clampf(v * 0.80, 0.0, 1.0),
				1.0
			))


static func _fill_metal(img: Image, heights: PackedFloat32Array) -> void:
	# Tarnished hammered bronze / aged steel with subtle patina & brushed grain
	for y in range(TEX_SIZE):
		var vy: float = float(y) / float(TEX_SIZE)
		var row_off: int = y * TEX_SIZE
		for x in range(TEX_SIZE):
			var vx: float = float(x) / float(TEX_SIZE)
			var sheen: float = sin((vx * 0.7 + vy * 0.3) * TAU * 2.0) * 0.038
			var brush_h: float = (_hash01(x >> 3, y, 307) - 0.5) * 0.075
			var brush_fine: float = (_hash01(x >> 1, y, 311) - 0.5) * 0.042
			var dimple_broad: float = (_hash01(x >> 4, y >> 4, 313) - 0.5) * 0.090
			var dimple_mid: float = (_hash01(x >> 3, y >> 3, 317) - 0.5) * 0.055
			var grit: float = (_hash01(x, y, 331) - 0.5) * 0.025

			var h: float = 0.52 + dimple_broad * 1.2 + dimple_mid * 1.1 + brush_h * 0.8 + brush_fine * 0.7
			var v: float = 0.62 + sheen + brush_h + brush_fine + dimple_broad + dimple_mid + grit

			# Tarnish & subtle bronze-green patina in recessed areas
			var patina: float = 0.0
			if h < 0.44:
				patina = clampf((0.44 - h) * 3.0 * _hash01(x >> 2, y >> 2, 337), 0.0, 0.45)
				v *= (1.0 - patina * 0.35)

			heights[row_off + x] = clampf(h, 0.0, 1.0)
			v = clampf(v, 0.24, 0.90)

			var cr: float = v * 0.97
			var cg: float = v * 0.96
			var cb: float = v * 0.94
			if patina > 0.001:
				cr = lerpf(cr, v * 0.66, patina)
				cg = lerpf(cg, v * 0.78, patina)
				cb = lerpf(cb, v * 0.70, patina)
			img.set_pixel(x, y, Color(clampf(cr, 0.0, 1.0), clampf(cg, 0.0, 1.0), clampf(cb, 0.0, 1.0), 1.0))


static func _fill_foliage(img: Image, heights: PackedFloat32Array) -> void:
	# Realistic dark pine needles / textured bark-leaf clusters
	for y in range(TEX_SIZE):
		var vy: float = float(y) / float(TEX_SIZE)
		var row_off: int = y * TEX_SIZE
		for x in range(TEX_SIZE):
			var vx: float = float(x) / float(TEX_SIZE)
			var canopy: float = _hash01(x >> 4, y >> 4, 389)
			var cluster: float = _hash01(x >> 3, y >> 3, 401)
			var sub: float = _hash01(x >> 2, y >> 2, 419)
			# Directional pine needle / leaf strokes
			var needle_a: float = sin((vx * 28.0 + vy * 18.0 + cluster * 3.1) * TAU) * 0.08
			var needle_b: float = cos((vx * -22.0 + vy * 30.0 + sub * 2.7) * TAU) * 0.07
			var fine: float = (_hash01(x, y, 433) - 0.5) * 0.08

			var h: float = 0.25 + canopy * 0.22 + cluster * 0.24 + sub * 0.16 + needle_a * 0.9 + needle_b * 0.9
			var v: float = 0.34 + canopy * 0.16 + cluster * 0.18 + sub * 0.12 + needle_a * 0.35 + needle_b * 0.35 + fine

			# Deep shadowed gaps between layered needle clusters
			if cluster < 0.26 and sub < 0.58:
				v *= 0.48
				h *= 0.42
			# Subtle muted sunlit tips
			elif cluster > 0.78 and sub > 0.58:
				v = minf(v + 0.10, 0.82)
				h = minf(h + 0.12, 1.0)

			heights[row_off + x] = clampf(h, 0.0, 1.0)
			v = clampf(v, 0.16, 0.82)
			# Grounded dark pine/olive coloration (not neon cartoon green)
			img.set_pixel(x, y, Color(v * 0.82, v * 0.94, v * 0.76, 1.0))
