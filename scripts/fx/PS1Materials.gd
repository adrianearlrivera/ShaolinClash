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
		"face":
			mat.set_shader_parameter("roughness_value", 0.64)
			mat.set_shader_parameter("metallic_value", 0.0)
			mat.set_shader_parameter("rim_strength", 0.03)
			norm_strength = 0.32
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
		"face":
			_fill_face(img, heights)
			bump_scale = 1.65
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


static func _fill_face(img: Image, heights: PackedFloat32Array) -> void:
	# 256x256 Shenmue II-style painted East Asian martial artist face aligned to HeadMesh front-planar UVs:
	# u = 0.5 center (0.0 left ear .. 1.0 right ear), v = 0.0 top forehead (gy=0.262) .. 1.0 chin (gy=0.052)
	var base_skin := Color(0.839, 0.659, 0.522, 1.0) # #D6A885
	var shadow_tint := Color(0.46, 0.31, 0.24, 1.0)
	var highlight_tint := Color(0.95, 0.80, 0.67, 1.0)
	var cheek_warm := Color(0.84, 0.54, 0.44, 1.0)
	var ink_brown := Color(0.118, 0.082, 0.063, 1.0) # #1E1510
	var lash_dark := Color(0.09, 0.065, 0.05, 1.0)
	var sclera_col := Color(0.925, 0.902, 0.863, 1.0) # #ECE6DC
	var iris_col := Color(0.165, 0.106, 0.071, 1.0) # #2A1B12
	var iris_rim := Color(0.30, 0.18, 0.10, 1.0)
	var dot_col := Color(0.33, 0.21, 0.14, 1.0)
	var upper_lip_col := Color(0.60, 0.36, 0.30, 1.0)
	var lower_lip_col := Color(0.71, 0.46, 0.38, 1.0)
	var lip_line_col := Color(0.24, 0.13, 0.11, 1.0)
	var nostril_col := Color(0.22, 0.12, 0.09, 1.0)

	var inv_max: float = 1.0 / float(TEX_SIZE - 1)
	for y in range(TEX_SIZE):
		var v: float = float(y) * inv_max
		var row_off: int = y * TEX_SIZE
		for x in range(TEX_SIZE):
			var u: float = float(x) * inv_max
			var du_c: float = u - 0.5
			var adu: float = absf(du_c)

			# Subtle organic skin pore micro-texture so face reads naturally up close
			var broad_n: float = (_hash01(x >> 4, y >> 4, 701) - 0.5) * 0.022
			var mid_n: float = (_hash01(x >> 2, y >> 2, 709) - 0.5) * 0.014
			var pore_raw: float = _hash01(x >> 1, y >> 1, 719)
			var pore: float = -0.012 if pore_raw > 0.94 else (pore_raw - 0.5) * 0.008
			var grain: float = (_hash01(x, y, 727) - 0.5) * 0.007

			var col: Color = base_skin
			var h: float = 0.50 + mid_n * 0.5 + pore * 1.4

			# 1. Broad sculptural AO & facial plane highlights
			# Forehead center warm highlight
			var fh_d: float = sqrt((du_c / 0.24) * (du_c / 0.24) + ((v - 0.25) / 0.13) * ((v - 0.25) / 0.13))
			if fh_d < 1.0:
				var fh_t: float = (1.0 - fh_d) * (1.0 - fh_d)
				col = col.lerp(highlight_tint, fh_t * 0.28)
				h += fh_t * 0.06

			# Temple & lateral jaw AO darkening
			if adu > 0.26:
				var side_ao: float = clampf((adu - 0.26) / 0.24, 0.0, 1.0)
				side_ao = side_ao * side_ao * (0.48 + 0.22 * smoothstep(0.55, 0.92, v))
				col = col.lerp(shadow_tint, side_ao * 0.62)
				h -= side_ao * 0.08
			# Extra temple concavity
			var tmp_d: float = sqrt(((adu - 0.36) / 0.13) * ((adu - 0.36) / 0.13) + ((v - 0.32) / 0.12) * ((v - 0.32) / 0.12))
			if tmp_d < 1.0:
				col = col.lerp(shadow_tint, (1.0 - tmp_d) * 0.22)

			# Subtle rosy-warm cheekbone tint & highlight
			var chk_d: float = sqrt(((adu - 0.21) / 0.14) * ((adu - 0.21) / 0.14) + ((v - 0.585) / 0.085) * ((v - 0.585) / 0.085))
			if chk_d < 1.0:
				var chk_t: float = (1.0 - chk_d) * (1.0 - chk_d)
				col = col.lerp(cheek_warm, chk_t * 0.24)
				col = col.lerp(highlight_tint, chk_t * 0.12)
				h += chk_t * 0.07

			# Soft shadow hollow under cheekbones
			var hol_d: float = sqrt(((adu - 0.28) / 0.15) * ((adu - 0.28) / 0.15) + ((v - 0.695) / 0.095) * ((v - 0.695) / 0.095))
			if hol_d < 1.0:
				var hol_t: float = (1.0 - hol_d) * (1.0 - hol_d)
				col = col.lerp(shadow_tint, hol_t * 0.26)
				h -= hol_t * 0.05

			# Brow ridge shadow recess above eyes
			var orb_d: float = sqrt(((adu - 0.16) / 0.125) * ((adu - 0.16) / 0.125) + ((v - 0.455) / 0.068) * ((v - 0.455) / 0.068))
			if orb_d < 1.0:
				var orb_t: float = (1.0 - orb_d) * (1.0 - orb_d)
				col = col.lerp(shadow_tint, orb_t * 0.34)
				h -= orb_t * 0.10

			# Lower brow furrow crease between eyebrows
			var fur_d: float = sqrt((du_c / 0.050) * (du_c / 0.050) + ((v - 0.405) / 0.035) * ((v - 0.405) / 0.035))
			if fur_d < 1.0:
				var fur_t: float = (1.0 - fur_d) * (1.0 - fur_d)
				col = col.lerp(shadow_tint, fur_t * 0.22)
				h -= fur_t * 0.06

			# Slight nasolabial crease shadow
			var nl_t: float = clampf(1.0 - absf(adu - (0.068 + (v - 0.61) * 0.48)) / 0.022, 0.0, 1.0)
			if v > 0.60 and v < 0.77:
				var nl_env: float = sin(((v - 0.60) / 0.17) * PI)
				col = col.lerp(shadow_tint, nl_t * nl_env * 0.20)
				h -= nl_t * nl_env * 0.04

			# Rounded chin highlight + bottom under-chin shading
			var chn_d: float = sqrt((du_c / 0.10) * (du_c / 0.10) + ((v - 0.885) / 0.055) * ((v - 0.885) / 0.055))
			if chn_d < 1.0:
				var chn_t: float = (1.0 - chn_d) * (1.0 - chn_d)
				col = col.lerp(highlight_tint, chn_t * 0.22)
				h += chn_t * 0.06
			if v > 0.915:
				var uc_t: float = clampf((v - 0.915) / 0.085, 0.0, 1.0)
				col = col.lerp(shadow_tint, uc_t * uc_t * 0.50)

			# 2. Six Shaolin forehead incense dots (two neat rows of 3)
			for row_i in range(2):
				var dv_dot: float = 0.232 if row_i == 0 else 0.270
				for col_i in range(3):
					var du_dot: float = 0.43 + float(col_i) * 0.07
					var dd: float = sqrt((u - du_dot) * (u - du_dot) + (v - dv_dot) * (v - dv_dot))
					if dd < 0.015:
						var dt: float = 1.0 - smoothstep(0.004, 0.015, dd)
						col = col.lerp(dot_col, dt * 0.78)
						h -= dt * 0.07

			# 3. Sculpted nose shading (bridge highlight, side shading, rounded tip, nostrils, philtrum)
			if v >= 0.42 and v <= 0.69:
				var nv: float = (v - 0.42) / 0.27
				# Bridge width widens gently near tip
				var bridge_w: float = lerpf(0.017, 0.025, clampf(nv * 1.15, 0.0, 1.0))
				# Center nose bridge highlight
				var br_t: float = clampf(1.0 - adu / bridge_w, 0.0, 1.0)
				var br_env: float = smoothstep(0.0, 0.18, nv) * (1.0 - smoothstep(0.76, 1.0, nv))
				col = col.lerp(highlight_tint, br_t * br_t * br_env * 0.46)
				h += br_t * br_env * 0.18

				# Soft warm-brown shading on sides of nose
				var ns_center: float = lerpf(0.030, 0.044, nv)
				var ns_t: float = clampf(1.0 - absf(adu - ns_center) / 0.024, 0.0, 1.0)
				var ns_env: float = smoothstep(0.04, 0.24, nv) * (1.0 - smoothstep(0.84, 1.0, nv))
				col = col.lerp(shadow_tint, ns_t * ns_env * 0.36)
				h -= ns_t * ns_env * 0.08

			# Rounded nose tip highlight
			var tip_d: float = sqrt((du_c / 0.028) * (du_c / 0.028) + ((v - 0.628) / 0.026) * ((v - 0.628) / 0.026))
			if tip_d < 1.0:
				var tip_t: float = (1.0 - tip_d) * (1.0 - tip_d)
				col = col.lerp(highlight_tint, tip_t * 0.42)
				h += tip_t * 0.16

			# Cast shadow under nose tip / alar base
			var un_d: float = sqrt((du_c / 0.058) * (du_c / 0.058) + ((v - 0.668) / 0.024) * ((v - 0.668) / 0.024))
			if un_d < 1.0:
				var un_t: float = (1.0 - un_d) * (1.0 - un_d)
				col = col.lerp(shadow_tint, un_t * 0.42)
				h -= un_t * 0.10

			# Two crisp dark nostril ovals at (0.465, 0.660) and (0.535, 0.660)
			for side_sign in [-1.0, 1.0]:
				var nu: float = (u - (0.5 + side_sign * 0.035))
				var nv_off: float = v - 0.658
				# Tilt nostril slightly inward-up
				var rot_u: float = nu * 0.90 + nv_off * side_sign * 0.44
				var rot_v: float = -nu * side_sign * 0.44 + nv_off * 0.90
				var nd: float = sqrt((rot_u / 0.0155) * (rot_u / 0.0155) + (rot_v / 0.0085) * (rot_v / 0.0085))
				if nd < 1.25:
					var nt: float = 1.0 - smoothstep(0.42, 1.18, nd)
					col = col.lerp(nostril_col, nt * 0.88)
					h -= nt * 0.22

			# Subtle philtrum dip between nose and upper lip
			if v > 0.675 and v < 0.742:
				var ph_v: float = sin(((v - 0.675) / 0.067) * PI)
				var ph_t: float = clampf(1.0 - adu / 0.015, 0.0, 1.0)
				col = col.lerp(shadow_tint, ph_t * ph_v * 0.20)
				h -= ph_t * ph_v * 0.06

			# 4. Strong, bold angled martial-arts eyebrows (u = 0.26..0.44 and 0.56..0.74, v ≈ 0.36..0.41)
			if adu >= 0.052 and adu <= 0.245:
				var bt: float = (adu - 0.056) / 0.184 # 0 = inner near nose, 1 = outer temple tail
				if bt >= -0.02 and bt <= 1.02:
					var btc: float = clampf(bt, 0.0, 1.0)
					# Fierce slight downward furrow at inner brow, strong arch near 0.65
					var brow_y: float = 0.404 - 0.030 * sin(btc * PI * 0.76) - 0.010 * btc
					var brow_half_h: float = lerpf(0.0165, 0.0065, btc * btc) + 0.005 * sin(btc * PI)
					var feather: float = (_hash01(x, y, 733) - 0.5) * 0.0045
					var bd: float = absf(v - brow_y) / maxf(0.002, brow_half_h)
					var end_fade: float = smoothstep(-0.02, 0.08, bt) * (1.0 - smoothstep(0.84, 1.02, bt))
					if bd < 1.35:
						var ba: float = (1.0 - smoothstep(0.55, 1.25, bd + feather * 18.0)) * end_fade
						col = col.lerp(ink_brown, ba * 0.94)
						h += ba * 0.12

			# 5. Unmistakable detailed eyes (centered at u = 0.34 and 0.66, v ≈ 0.44..0.51)
			for side_sign in [-1.0, 1.0]:
				var eye_cu: float = 0.5 + side_sign * 0.16 # 0.34 and 0.66
				var eye_cv: float = 0.478
				var eu: float = (u - eye_cu) * side_sign # negative = inner corner, positive = outer corner
				var ev: float = v - eye_cv
				var eye_hw: float = 0.072 # ~18.4px half width

				# Upper eyelid crease arc above eye
				if absf(eu) < eye_hw * 1.12:
					var ct: float = eu / (eye_hw * 1.12)
					var crease_v: float = -0.026 - 0.008 * (1.0 - ct * ct) - ct * 0.004
					var cd: float = absf(ev - crease_v)
					if cd < 0.009:
						var ca: float = (1.0 - smoothstep(0.001, 0.009, cd)) * (1.0 - ct * ct * 0.7)
						col = col.lerp(shadow_tint, ca * 0.58)
						h -= ca * 0.10

				if absf(eu) <= eye_hw * 1.06:
					var en: float = clampf(eu / eye_hw, -1.0, 1.0)
					# Almond aperture curve: slightly higher arch toward center-inner, crisp outer lift
					var corner_lift: float = -en * 0.006
					var arch: float = maxf(0.0, 1.0 - en * en)
					var top_edge: float = corner_lift - 0.0225 * pow(arch, 0.68)
					var bot_edge: float = corner_lift + 0.0175 * pow(arch, 0.76)

					# Inside sclera aperture
					if ev >= top_edge - 0.002 and ev <= bot_edge + 0.002:
						var in_top: float = smoothstep(top_edge - 0.002, top_edge + 0.003, ev)
						var in_bot: float = 1.0 - smoothstep(bot_edge - 0.003, bot_edge + 0.002, ev)
						var aperture_mask: float = in_top * in_bot

						# Off-white sclera shaded near upper lid & corners
						var sc_col: Color = sclera_col
						var top_ao: float = clampf(1.0 - (ev - top_edge) / 0.012, 0.0, 1.0)
						sc_col = sc_col.lerp(Color(0.62, 0.56, 0.52, 1.0), top_ao * 0.45 + absf(en) * 0.18)

						# Rich dark brown iris + pupil + crisp bright specular catchlight
						var idist: float = sqrt(eu * eu + (ev - 0.002) * (ev - 0.002))
						var iris_r: float = 0.029
						if idist < iris_r + 0.004:
							var iris_m: float = 1.0 - smoothstep(iris_r - 0.002, iris_r + 0.003, idist)
							var i_col: Color = iris_col
							# Subtle warm amber highlight on lower iris crescent
							if ev > 0.004:
								i_col = i_col.lerp(iris_rim, clampf((ev - 0.004) / 0.016, 0.0, 1.0) * 0.55)
							# Outer dark limbal ring
							var limbal: float = smoothstep(iris_r * 0.72, iris_r, idist)
							i_col = i_col.lerp(lash_dark, limbal * 0.80)
							# Solid black pupil
							if idist < 0.0135:
								var pup_m: float = 1.0 - smoothstep(0.009, 0.0135, idist)
								i_col = i_col.lerp(Color(0.03, 0.025, 0.025, 1.0), pup_m)
							sc_col = sc_col.lerp(i_col, iris_m)

						# Crisp 2px bright white specular catchlight (upper-left)
						var glint_d: float = sqrt((u - (eye_cu - 0.009)) * (u - (eye_cu - 0.009)) + (v - (eye_cv - 0.009)) * (v - (eye_cv - 0.009)))
						if glint_d < 0.0095:
							var gl_m: float = 1.0 - smoothstep(0.004, 0.0095, glint_d)
							sc_col = sc_col.lerp(Color(1.0, 1.0, 1.0, 1.0), gl_m * 0.96)

						col = col.lerp(sc_col, aperture_mask)
						h = lerpf(h, 0.43, aperture_mask * 0.45)

					# Bold dark upper lashline
					var ul_thick: float = lerpf(0.0085, 0.0045, absf(en))
					var uld: float = absf(ev - (top_edge - 0.0015))
					if uld < ul_thick + 0.004:
						var ula: float = (1.0 - smoothstep(ul_thick * 0.45, ul_thick + 0.003, uld)) * (1.0 - smoothstep(0.92, 1.06, absf(eu / eye_hw)))
						col = col.lerp(lash_dark, ula * 0.96)
						h += ula * 0.09

					# Softer lower eyelid rim line
					var lld: float = absf(ev - (bot_edge + 0.002))
					if lld < 0.007:
						var lla: float = (1.0 - smoothstep(0.001, 0.007, lld)) * (1.0 - en * en * 0.55)
						col = col.lerp(shadow_tint.darkened(0.35), lla * 0.52)
						h += lla * 0.05

			# 6. Expressive determined mouth & lips (u = 0.39..0.61, v = 0.74..0.81)
			var mouth_hw: float = 0.110
			if adu <= mouth_hw * 1.12:
				var mt: float = clampf(adu / mouth_hw, 0.0, 1.0)
				# Slight stern curve turning subtly down at corners
				var part_v: float = 0.770 + 0.005 * mt * mt - 0.0015 * (1.0 - mt)
				var lip_env: float = pow(maxf(0.0, 1.0 - mt * mt), 0.75)

				# Subtle Cupid's bow along top of upper lip
				var bow: float = 0.005 * exp(-pow((adu - 0.022) / 0.018, 2.0))
				var ul_top: float = part_v - 0.020 * lip_env - bow
				var ll_bot: float = part_v + 0.025 * lip_env

				# Upper lip (muted rose-brown)
				if v >= ul_top - 0.004 and v <= part_v + 0.002:
					var ulm: float = smoothstep(ul_top - 0.004, ul_top + 0.004, v) * (1.0 - smoothstep(0.88, 1.08, adu / mouth_hw))
					col = col.lerp(upper_lip_col, ulm * 0.78)
					h += ulm * 0.08

				# Lower lip (slightly lighter, fuller with center highlight)
				if v >= part_v - 0.001 and v <= ll_bot + 0.004:
					var llm: float = (1.0 - smoothstep(ll_bot - 0.005, ll_bot + 0.004, v)) * (1.0 - smoothstep(0.86, 1.06, adu / mouth_hw))
					var ll_c: Color = lower_lip_col
					var lh_d: float = sqrt((du_c / 0.042) * (du_c / 0.042) + ((v - (part_v + 0.012)) / 0.010) * ((v - (part_v + 0.012)) / 0.010))
					if lh_d < 1.0:
						ll_c = ll_c.lerp(highlight_tint, (1.0 - lh_d) * 0.28)
					col = col.lerp(ll_c, llm * 0.80)
					h += llm * 0.10

				# Crisp dark lip parting line
				var lpd: float = absf(v - part_v)
				if lpd < 0.0075:
					var lpa: float = (1.0 - smoothstep(0.0015, 0.0068, lpd)) * (1.0 - smoothstep(0.88, 1.08, adu / mouth_hw))
					col = col.lerp(lip_line_col, lpa * 0.88)
					h -= lpa * 0.14

			# Soft chin crease shadow below lower lip (v ≈ 0.83)
			var cc_d: float = sqrt((du_c / 0.070) * (du_c / 0.070) + ((v - 0.830) / 0.024) * ((v - 0.830) / 0.024))
			if cc_d < 1.0:
				var cc_t: float = (1.0 - cc_d) * (1.0 - cc_d)
				col = col.lerp(shadow_tint, cc_t * 0.36)
				h -= cc_t * 0.08

			# Apply subtle organic skin grain
			var lum_shift: float = broad_n + mid_n + pore * 0.5 + grain
			heights[row_off + x] = clampf(h, 0.0, 1.0)
			img.set_pixel(x, y, Color(
				clampf(col.r + lum_shift, 0.0, 1.0),
				clampf(col.g + lum_shift * 0.94, 0.0, 1.0),
				clampf(col.b + lum_shift * 0.88, 0.0, 1.0),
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
