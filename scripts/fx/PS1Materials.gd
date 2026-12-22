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
			norm_strength = 0.16
		"hair":
			mat.set_shader_parameter("roughness_value", 0.46)
			mat.set_shader_parameter("metallic_value", 0.05)
			mat.set_shader_parameter("rim_strength", 0.04)
			norm_strength = 0.35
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
			bump_scale = 0.7
		"hair":
			_fill_hair(img, heights)
			bump_scale = 1.4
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
	# 256x256 clean, understated, handsome martial-artist face (Sifu / Shenmue II style)
	# Aligned to HeadMesh front-planar UVs:
	# u = 0.5 center (0.0 left ear .. 1.0 right ear), v = 0.0 top forehead (gy=0.262) .. 1.0 chin (gy=0.052)
	var base_skin := Color(0.812, 0.631, 0.502, 1.0) # #CFA180 even warm natural skin tone
	var soft_shade := Color(0.66, 0.48, 0.37, 1.0)
	var soft_light := Color(0.89, 0.72, 0.59, 1.0)
	var brow_col := Color(0.145, 0.106, 0.078, 1.0) # #251B14 dark brown
	var lid_col := Color(0.16, 0.115, 0.085, 1.0)
	var sclera_col := Color(0.867, 0.835, 0.792, 1.0) # #DDD5CA muted natural off-white
	var iris_col := Color(0.141, 0.094, 0.063, 1.0) # #241810 dark warm brown
	var mouth_col := Color(0.561, 0.369, 0.290, 1.0) # #8F5E4A natural muted closed mouth
	var lip_shade := Color(0.69, 0.49, 0.40, 1.0)

	var inv_max: float = 1.0 / float(TEX_SIZE - 1)
	for y in range(TEX_SIZE):
		var v: float = float(y) * inv_max
		var row_off: int = y * TEX_SIZE
		for x in range(TEX_SIZE):
			var u: float = float(x) * inv_max
			var du_c: float = u - 0.5
			var adu: float = absf(du_c)

			# Very faint fine skin grain only — smooth, clean complexion
			var grain: float = (_hash01(x, y, 727) - 0.5) * 0.005
			var col: Color = base_skin
			var h: float = 0.50

			# 1. Soft, understated cheekbone & jaw-edge shading only
			# Gentle lateral jaw/temple falloff
			if adu > 0.30:
				var side_t: float = clampf((adu - 0.30) / 0.20, 0.0, 1.0)
				side_t = side_t * side_t
				col = col.lerp(soft_shade, side_t * 0.30)
				h -= side_t * 0.04

			# Very soft cheekbone highlight
			var chk_d: float = sqrt(((adu - 0.20) / 0.14) * ((adu - 0.20) / 0.14) + ((v - 0.585) / 0.09) * ((v - 0.585) / 0.09))
			if chk_d < 1.0:
				var chk_t: float = (1.0 - chk_d) * (1.0 - chk_d)
				col = col.lerp(soft_light, chk_t * 0.14)
				h += chk_t * 0.03

			# Gentle under-chin fade
			if v > 0.90:
				var uc_t: float = clampf((v - 0.90) / 0.10, 0.0, 1.0)
				col = col.lerp(soft_shade, uc_t * uc_t * 0.28)

			# 2. Very subtle, clean nose bridge highlight & tiny soft nostril hints
			if v >= 0.44 and v <= 0.65:
				var nv: float = (v - 0.44) / 0.21
				var br_w: float = lerpf(0.014, 0.020, nv)
				var br_t: float = clampf(1.0 - adu / br_w, 0.0, 1.0)
				var br_env: float = smoothstep(0.0, 0.20, nv) * (1.0 - smoothstep(0.75, 1.0, nv))
				col = col.lerp(soft_light, br_t * br_t * br_env * 0.26)
				h += br_t * br_env * 0.08

			var tip_d: float = sqrt((du_c / 0.022) * (du_c / 0.022) + ((v - 0.630) / 0.020) * ((v - 0.630) / 0.020))
			if tip_d < 1.0:
				var tip_t: float = (1.0 - tip_d) * (1.0 - tip_d)
				col = col.lerp(soft_light, tip_t * 0.18)
				h += tip_t * 0.05

			# Tiny soft nostril shadow hints (understated, never dark circles)
			for side_sign in [-1.0, 1.0]:
				var nu: float = u - (0.5 + side_sign * 0.030)
				var nv_off: float = v - 0.658
				var nd: float = sqrt((nu / 0.013) * (nu / 0.013) + (nv_off / 0.006) * (nv_off / 0.006))
				if nd < 1.1:
					var nt: float = 1.0 - smoothstep(0.25, 1.1, nd)
					col = col.lerp(soft_shade.darkened(0.18), nt * 0.40)
					h -= nt * 0.04

			# 3. Clean, sleek, understated dark-brown eyebrows (slim tapered arch)
			if adu >= 0.068 and adu <= 0.238:
				var bt: float = (adu - 0.068) / 0.170
				var brow_y: float = 0.408 - 0.018 * sin(bt * PI * 0.78) - 0.006 * bt
				var brow_hh: float = lerpf(0.0115, 0.0045, bt * bt) + 0.002 * sin(bt * PI)
				var bd: float = absf(v - brow_y) / maxf(0.002, brow_hh)
				var end_fade: float = smoothstep(0.0, 0.10, bt) * (1.0 - smoothstep(0.84, 1.0, bt))
				if bd < 1.25:
					var ba: float = (1.0 - smoothstep(0.45, 1.20, bd)) * end_fade
					col = col.lerp(brow_col, ba * 0.88)
					h += ba * 0.04

			# 4. Clean, natural narrow almond eyes (proportionate, calm focus)
			for side_sign in [-1.0, 1.0]:
				var eye_cu: float = 0.5 + side_sign * 0.155
				var eye_cv: float = 0.476
				var eu: float = (u - eye_cu) * side_sign
				var ev: float = v - eye_cv
				var eye_hw: float = 0.064

				if absf(eu) <= eye_hw * 1.04:
					var en: float = clampf(eu / eye_hw, -1.0, 1.0)
					var corner_lift: float = -en * 0.0045
					var arch: float = maxf(0.0, 1.0 - en * en)
					# Narrower, natural almond aperture
					var top_edge: float = corner_lift - 0.0155 * pow(arch, 0.72)
					var bot_edge: float = corner_lift + 0.0115 * pow(arch, 0.80)

					if ev >= top_edge - 0.0015 and ev <= bot_edge + 0.0015:
						var in_top: float = smoothstep(top_edge - 0.0015, top_edge + 0.0025, ev)
						var in_bot: float = 1.0 - smoothstep(bot_edge - 0.0025, bot_edge + 0.0015, ev)
						var mask: float = in_top * in_bot

						# Soft muted off-white sclera with gentle upper-lid shadow
						var sc_col: Color = sclera_col
						var top_ao: float = clampf(1.0 - (ev - top_edge) / 0.010, 0.0, 1.0)
						sc_col = sc_col.lerp(soft_shade, top_ao * 0.28 + absf(en) * 0.12)

						# Dark warm-brown iris scaled cleanly inside narrow aperture
						var idist: float = sqrt(eu * eu + (ev - 0.001) * (ev - 0.001))
						var iris_r: float = 0.023
						if idist < iris_r + 0.003:
							var iris_m: float = 1.0 - smoothstep(iris_r - 0.002, iris_r + 0.0025, idist)
							var i_col: Color = iris_col
							if idist < 0.010:
								i_col = i_col.lerp(Color(0.05, 0.035, 0.025, 1.0), 1.0 - smoothstep(0.006, 0.010, idist))
							sc_col = sc_col.lerp(i_col, iris_m)

						# Subtle crisp 1px glint
						var glint_d: float = sqrt((u - (eye_cu - 0.006)) * (u - (eye_cu - 0.006)) + (v - (eye_cv - 0.005)) * (v - (eye_cv - 0.005)))
						if glint_d < 0.0045:
							var gl_m: float = 1.0 - smoothstep(0.0015, 0.0045, glint_d)
							sc_col = sc_col.lerp(Color(0.95, 0.93, 0.90, 1.0), gl_m * 0.78)

						col = col.lerp(sc_col, mask)
						h = lerpf(h, 0.46, mask * 0.35)

					# Thin natural upper lid shadow line
					var ul_thick: float = lerpf(0.0060, 0.0030, absf(en))
					var uld: float = absf(ev - (top_edge - 0.0012))
					if uld < ul_thick + 0.003:
						var ula: float = (1.0 - smoothstep(ul_thick * 0.40, ul_thick + 0.0025, uld)) * (1.0 - smoothstep(0.90, 1.04, absf(eu / eye_hw)))
						col = col.lerp(lid_col, ula * 0.90)
						h += ula * 0.04

			# 5. Clean, subtle natural closed mouth line (#8F5E4A) + gentle lower-lip shadow
			var mouth_hw: float = 0.095
			if adu <= mouth_hw * 1.05:
				var mt: float = clampf(adu / mouth_hw, 0.0, 1.0)
				var part_v: float = 0.768 + 0.0025 * mt * mt
				var lip_env: float = pow(maxf(0.0, 1.0 - mt * mt), 0.8)

				# Very soft subtle lower-lip tint & under-lip shadow
				if v > part_v and v < part_v + 0.022 * lip_env:
					var ll_t: float = 1.0 - smoothstep(part_v + 0.004, part_v + 0.020 * lip_env, v)
					col = col.lerp(lip_shade, ll_t * 0.36 * lip_env)
					h += ll_t * 0.03 * lip_env

				# Thin clean closed mouth line
				var lpd: float = absf(v - part_v)
				if lpd < 0.0055:
					var lpa: float = (1.0 - smoothstep(0.001, 0.0052, lpd)) * (1.0 - smoothstep(0.84, 1.04, adu / mouth_hw))
					col = col.lerp(mouth_col, lpa * 0.85)
					h -= lpa * 0.05

			# Subtle shadow beneath lower lip
			var cc_d: float = sqrt((du_c / 0.052) * (du_c / 0.052) + ((v - 0.808) / 0.016) * ((v - 0.808) / 0.016))
			if cc_d < 1.0:
				var cc_t: float = (1.0 - cc_d) * (1.0 - cc_d)
				col = col.lerp(soft_shade, cc_t * 0.16)
				h -= cc_t * 0.02

			heights[row_off + x] = clampf(h, 0.0, 1.0)
			img.set_pixel(x, y, Color(
				clampf(col.r + grain, 0.0, 1.0),
				clampf(col.g + grain * 0.94, 0.0, 1.0),
				clampf(col.b + grain * 0.88, 0.0, 1.0),
				1.0
			))


static func _fill_hair(img: Image, heights: PackedFloat32Array) -> void:
	# 256x256 fine dark silk-hair strands with subtle anisotropic sheen
	for y in range(TEX_SIZE):
		var vy: float = float(y) / float(TEX_SIZE)
		var row_off: int = y * TEX_SIZE
		for x in range(TEX_SIZE):
			var vx: float = float(x) / float(TEX_SIZE)
			# Fine parallel silk strands flowing smoothly along V with slight organic wave
			var wave: float = sin(vy * TAU * 2.0 + vx * TAU * 1.0) * 1.6
			var strand_a: float = sin((vx * 48.0 + wave * 0.15) * TAU) * 0.5 + 0.5
			var strand_b: float = sin((vx * 112.0 - wave * 0.10) * TAU + _hash01(x >> 2, 13, 811) * TAU) * 0.5 + 0.5
			var clumping: float = (_hash01(x >> 3, y >> 5, 823) - 0.5) * 0.16
			var fine: float = (_hash01(x, y >> 2, 827) - 0.5) * 0.06

			# Subtle horizontal silk-sheen ribbon across hair volume
			var sheen_band: float = pow(maxf(0.0, sin((vy + sin(vx * TAU * 2.0) * 0.04) * TAU * 2.0)), 6.0) * 0.18

			var h: float = clampf(0.45 + strand_a * 0.28 + strand_b * 0.16 + clumping * 0.5, 0.0, 1.0)
			heights[row_off + x] = h

			var v: float = clampf(0.68 + (strand_a - 0.5) * 0.20 + (strand_b - 0.5) * 0.10 + clumping + fine + sheen_band, 0.42, 1.0)
			img.set_pixel(x, y, Color(
				clampf(v * 1.00, 0.0, 1.0),
				clampf(v * 0.96, 0.0, 1.0),
				clampf(v * 0.93, 0.0, 1.0),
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
