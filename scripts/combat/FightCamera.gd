class_name FightCamera
extends Camera3D

enum CamMode { THIRD_PERSON, SIDE_VIEW }

signal camera_mode_changed(label: String)

@export var cam_mode: CamMode = CamMode.THIRD_PERSON

@export_group("Side View")
@export var min_x: float = -3.2
@export var max_x: float = 3.2
@export var min_z: float = 7.8
@export var max_z: float = 12.5

@export_group("Third Person")
@export var tp_distance: float = 3.25
@export var tp_height: float = 1.75
@export var tp_shoulder_offset: float = 2.75
@export var tp_look_bias: float = 0.5
@export var tp_look_height: float = 1.05
@export var tp_min_x: float = -9.5
@export var tp_max_x: float = 9.5
@export var tp_min_z: float = -3.8
@export var tp_max_z: float = 8.5
@export var tp_min_y: float = 1.2

@export_group("Feel")
@export var follow_speed: float = 7.5
@export var look_speed: float = 10.0
@export var shake_decay: float = 3.6
@export var max_shake_offset: float = 0.42

@export_group("Dynamic Framing")
@export var fwd_damping_speed: float = 5.5
@export var lead_ahead_strength: float = 0.22
@export var lead_ahead_max: float = 0.95
@export var lead_ahead_speed: float = 6.5
@export var jump_deadzone: float = 0.22
@export var jump_track_speed: float = 6.0
@export var jump_pos_scale: float = 0.34
@export var jump_look_scale: float = 0.52
@export var fov_speed: float = 5.0
@export var fov_distance_boost: float = 1.65
@export var fov_velocity_boost: float = 0.32
@export var max_fov_boost: float = 8.5

var _p1: Node3D = null
var _p2: Node3D = null

var _shake: float = 0.0
var _shake_time: float = 0.0
var _base_pos: Vector3 = Vector3(-4.2, 1.75, 3.2)
var _look_pos: Vector3 = Vector3(0.0, 1.05, 0.0)
var _last_fwd: Vector3 = Vector3(1.0, 0.0, 0.0)
var _smoothed_fwd: Vector3 = Vector3(1.0, 0.0, 0.0)
var _lead_offset: Vector3 = Vector3.ZERO
var _jump_y: float = 0.0
var _base_fov: float = 75.0
var _current_fov: float = 75.0
var _prev_p1_pos: Vector3 = Vector3.ZERO
var _prev_p2_pos: Vector3 = Vector3.ZERO
var _has_prev_p1: bool = false
var _has_prev_p2: bool = false

var _hitstop_active: bool = false
var _hitstop_end_ms: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _prev_toggle_pressed: bool = false


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_base_pos = global_position
	_base_fov = fov
	_current_fov = fov
	_prev_toggle_pressed = _is_toggle_pressed()


func _exit_tree() -> void:
	if _hitstop_active:
		_hitstop_active = false
		Engine.time_scale = 1.0


func set_targets(p1: Node3D, p2: Node3D) -> void:
	_p1 = p1
	_p2 = p2
	_lead_offset = Vector3.ZERO
	_jump_y = _compute_target_jump_y()
	_has_prev_p1 = _p1 != null and is_instance_valid(_p1)
	_has_prev_p2 = _p2 != null and is_instance_valid(_p2)
	if _has_prev_p1:
		_prev_p1_pos = _p1.global_position
	if _has_prev_p2:
		_prev_p2_pos = _p2.global_position
	if _has_prev_p1 and _has_prev_p2:
		var init_to_p2 := Vector3(
			_p2.global_position.x - _p1.global_position.x,
			0.0,
			_p2.global_position.z - _p1.global_position.z
		)
		if init_to_p2.length_squared() > 0.0025:
			_last_fwd = init_to_p2.normalized()
	_smoothed_fwd = _last_fwd
	var pose: Dictionary = _compute_target_pose()
	_base_pos = pose["pos"]
	_look_pos = pose["look"]
	_current_fov = _compute_target_fov(0.0)
	fov = _current_fov
	global_position = _base_pos
	if global_position.distance_squared_to(_look_pos) > 0.0004:
		look_at(_look_pos, Vector3.UP)


func set_camera_mode(mode: CamMode) -> void:
	if cam_mode == mode:
		return
	cam_mode = mode
	camera_mode_changed.emit(_get_mode_label(cam_mode))


func toggle_camera_mode() -> String:
	if cam_mode == CamMode.THIRD_PERSON:
		cam_mode = CamMode.SIDE_VIEW
	else:
		cam_mode = CamMode.THIRD_PERSON
	var label: String = _get_mode_label(cam_mode)
	camera_mode_changed.emit(label)
	return label


func add_shake(amount: float) -> void:
	_shake = clampf(_shake + maxf(amount, 0.0), 0.0, 1.5)


func trigger_hitstop(duration: float) -> void:
	var clamped_duration: float = maxf(duration, 0.0)
	if clamped_duration <= 0.0:
		return
	var now_ms: int = Time.get_ticks_msec()
	var end_ms: int = now_ms + int(clamped_duration * 1000.0)
	if _hitstop_active:
		_hitstop_end_ms = maxi(_hitstop_end_ms, end_ms)
	else:
		_hitstop_active = true
		_hitstop_end_ms = end_ms
	Engine.time_scale = 0.08


func _process(delta: float) -> void:
	# Always restore Engine.time_scale on real-time wall clock
	if _hitstop_active and Time.get_ticks_msec() >= _hitstop_end_ms:
		_hitstop_active = false
		Engine.time_scale = 1.0

	# Edge-detected toggle on V key or PS5 R3 (JOY_BUTTON_RIGHT_STICK)
	var toggle_pressed: bool = _is_toggle_pressed()
	if toggle_pressed and not _prev_toggle_pressed:
		toggle_camera_mode()
	_prev_toggle_pressed = toggle_pressed

	var unscaled_delta: float = delta
	if Engine.time_scale > 0.001 and Engine.time_scale < 0.999:
		unscaled_delta = clampf(delta / Engine.time_scale, 0.0, 0.05)
	else:
		unscaled_delta = clampf(delta, 0.0, 0.05)

	# Update smoothed tracking states using frame-rate-independent exponential damping
	var lead_sample: Dictionary = _compute_target_lead(unscaled_delta)
	var target_lead: Vector3 = lead_sample["lead"]
	var active_speed_xz: float = lead_sample["speed"]
	var lead_blend: float = 1.0 - exp(-lead_ahead_speed * unscaled_delta)
	_lead_offset = _lead_offset.lerp(target_lead, lead_blend)

	var target_jump_y: float = _compute_target_jump_y()
	var jump_blend: float = 1.0 - exp(-jump_track_speed * unscaled_delta)
	_jump_y = lerpf(_jump_y, target_jump_y, jump_blend)

	_update_smoothed_forward(unscaled_delta)

	var pose: Dictionary = _compute_target_pose()
	var target_pos: Vector3 = pose["pos"]
	var target_look: Vector3 = pose["look"]

	var pos_blend: float = 1.0 - exp(-follow_speed * unscaled_delta)
	var look_blend: float = 1.0 - exp(-look_speed * unscaled_delta)
	_base_pos = _base_pos.lerp(target_pos, pos_blend)
	_look_pos = _look_pos.lerp(target_look, look_blend)

	var target_fov: float = _compute_target_fov(active_speed_xz)
	var fov_blend: float = 1.0 - exp(-fov_speed * unscaled_delta)
	_current_fov = lerpf(_current_fov, target_fov, fov_blend)
	fov = _current_fov

	# Exponentially decaying dramatic camera shake
	var shake_offset := Vector3.ZERO
	if _shake > 0.001:
		_shake_time += unscaled_delta * 55.0
		var intensity: float = _shake * _shake * max_shake_offset
		shake_offset.x = (sin(_shake_time * 1.7) * 0.6 + _rng.randf_range(-0.4, 0.4)) * intensity
		shake_offset.y = (cos(_shake_time * 2.3) * 0.6 + _rng.randf_range(-0.4, 0.4)) * intensity
		shake_offset.z = sin(_shake_time * 3.1) * intensity * 0.25
		_shake *= exp(-shake_decay * unscaled_delta)
	else:
		_shake = 0.0

	global_position = _base_pos + shake_offset

	var final_look: Vector3 = _look_pos + shake_offset * 0.35
	if global_position.distance_squared_to(final_look) > 0.0004:
		look_at(final_look, Vector3.UP)


func _update_smoothed_forward(dt: float) -> void:
	if _has_valid_targets():
		var to_p2 := Vector3(
			_p2.global_position.x - _p1.global_position.x,
			0.0,
			_p2.global_position.z - _p1.global_position.z
		)
		if to_p2.length_squared() > 0.09:
			_last_fwd = to_p2.normalized()
	var fwd_blend: float = 1.0 - exp(-fwd_damping_speed * dt)
	var blended: Vector3 = _smoothed_fwd.lerp(_last_fwd, fwd_blend)
	if blended.length_squared() < 0.001:
		var side: Vector3 = _smoothed_fwd.cross(Vector3.UP)
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		blended = side.normalized()
	else:
		blended = blended.normalized()
	_smoothed_fwd = blended


func _sample_horizontal_velocity(node: Node3D, prev_pos: Vector3, has_prev: bool, dt: float) -> Vector3:
	if node is CharacterBody3D:
		var body_vel: Vector3 = (node as CharacterBody3D).velocity
		return Vector3(body_vel.x, 0.0, body_vel.z)
	if has_prev and dt > 0.0001:
		var diff: Vector3 = node.global_position - prev_pos
		return Vector3(diff.x / dt, 0.0, diff.z / dt)
	return Vector3.ZERO


func _compute_target_lead(dt: float) -> Dictionary:
	var p1_valid: bool = _p1 != null and is_instance_valid(_p1)
	var p2_valid: bool = _p2 != null and is_instance_valid(_p2)
	var v1 := Vector3.ZERO
	var v2 := Vector3.ZERO

	if p1_valid:
		v1 = _sample_horizontal_velocity(_p1, _prev_p1_pos, _has_prev_p1, dt)
		_prev_p1_pos = _p1.global_position
		_has_prev_p1 = true
	else:
		_has_prev_p1 = false

	if p2_valid:
		v2 = _sample_horizontal_velocity(_p2, _prev_p2_pos, _has_prev_p2, dt)
		_prev_p2_pos = _p2.global_position
		_has_prev_p2 = true
	else:
		_has_prev_p2 = false

	var weighted_vel := Vector3.ZERO
	if p1_valid and p2_valid:
		if cam_mode == CamMode.THIRD_PERSON:
			weighted_vel = v1 * 0.7 + v2 * 0.3
		else:
			weighted_vel = (v1 + v2) * 0.5
	elif p1_valid:
		weighted_vel = v1
	elif p2_valid:
		weighted_vel = v2

	var lead := weighted_vel * lead_ahead_strength
	if lead.length() > lead_ahead_max:
		lead = lead.normalized() * lead_ahead_max
	var peak_speed: float = maxf(v1.length(), v2.length())
	return {"lead": lead, "speed": peak_speed}


func _compute_target_jump_y() -> float:
	var p1_valid: bool = _p1 != null and is_instance_valid(_p1)
	var p2_valid: bool = _p2 != null and is_instance_valid(_p2)
	var raw_y: float = 0.0
	if p1_valid and p2_valid:
		var p1_y: float = _p1.global_position.y
		var p2_y: float = _p2.global_position.y
		var peak_y: float = maxf(p1_y, p2_y)
		var avg_y: float = (p1_y + p2_y) * 0.5
		raw_y = peak_y * 0.65 + avg_y * 0.35
	elif p1_valid:
		raw_y = _p1.global_position.y
	elif p2_valid:
		raw_y = _p2.global_position.y
	return maxf(0.0, raw_y - jump_deadzone)


func _compute_target_fov(active_speed_xz: float) -> float:
	var dist_xz: float = 2.6
	if _has_valid_targets():
		var p1_pos: Vector3 = _p1.global_position
		var p2_pos: Vector3 = _p2.global_position
		dist_xz = Vector2(p1_pos.x - p2_pos.x, p1_pos.z - p2_pos.z).length()
	var dist_factor: float = clampf((dist_xz - 2.6) * 0.18, 0.0, 1.0)
	var speed_factor: float = clampf((active_speed_xz - 1.5) / 8.0, 0.0, 1.0)
	var boost: float = minf(
		max_fov_boost,
		dist_factor * fov_distance_boost + speed_factor * fov_velocity_boost * 6.0
	)
	return _base_fov + boost


func _compute_target_pose() -> Dictionary:
	if cam_mode == CamMode.SIDE_VIEW:
		return _compute_side_view_pose()
	return _compute_third_person_pose()


func _compute_third_person_pose() -> Dictionary:
	var p1_valid: bool = _p1 != null and is_instance_valid(_p1)
	var p2_valid: bool = _p2 != null and is_instance_valid(_p2)
	var fwd: Vector3 = _smoothed_fwd
	if fwd.length_squared() < 0.001:
		fwd = Vector3(1.0, 0.0, 0.0)
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()

	if p1_valid and p2_valid:
		var p1_pos: Vector3 = _p1.global_position
		var p2_pos: Vector3 = _p2.global_position
		var to_p2 := Vector3(p2_pos.x - p1_pos.x, 0.0, p2_pos.z - p1_pos.z)
		var dist_xz: float = to_p2.length()

		# Cinematic 3/4 diagonal duel angle (~40 deg off P1's flank) so both
		# fighters' silhouettes, stances, and weapons stay visible side-by-side.
		var extra_dist: float = clampf((dist_xz - 2.2) * 0.38, 0.0, 2.2)
		var back_dist: float = tp_distance + extra_dist * 0.8
		var side_dist: float = tp_shoulder_offset + extra_dist * 0.72
		var desired_pos := p1_pos - fwd * back_dist + right * side_dist + _lead_offset * 0.55
		desired_pos.x = clampf(desired_pos.x, tp_min_x, tp_max_x)
		desired_pos.z = clampf(desired_pos.z, tp_min_z, tp_max_z)
		desired_pos.y = maxf(tp_min_y, tp_height + _jump_y * jump_pos_scale)

		var look_xz: Vector3 = p1_pos.lerp(p2_pos, tp_look_bias) + _lead_offset
		var desired_look := Vector3(look_xz.x, tp_look_height + _jump_y * jump_look_scale, look_xz.z)
		return {"pos": desired_pos, "look": desired_look}

	if p1_valid:
		var p1_only: Vector3 = _p1.global_position
		var pos_only := p1_only - fwd * tp_distance + right * tp_shoulder_offset + _lead_offset * 0.55
		pos_only.x = clampf(pos_only.x, tp_min_x, tp_max_x)
		pos_only.z = clampf(pos_only.z, tp_min_z, tp_max_z)
		pos_only.y = maxf(tp_min_y, tp_height + _jump_y * jump_pos_scale)
		var look_only := p1_only + fwd * 2.5 + _lead_offset + Vector3(0.0, tp_look_height + _jump_y * jump_look_scale, 0.0)
		return {"pos": pos_only, "look": look_only}

	if p2_valid:
		var p2_only: Vector3 = _p2.global_position
		var pos_p2 := Vector3(
			clampf(p2_only.x - tp_distance * 0.6 + _lead_offset.x * 0.55, tp_min_x, tp_max_x),
			maxf(tp_min_y, tp_height + _jump_y * jump_pos_scale),
			clampf(p2_only.z + tp_distance + _lead_offset.z * 0.55, tp_min_z, tp_max_z)
		)
		var look_p2 := Vector3(p2_only.x + _lead_offset.x, tp_look_height + _jump_y * jump_look_scale, p2_only.z + _lead_offset.z)
		return {"pos": pos_p2, "look": look_p2}

	return {"pos": Vector3(-3.4, tp_height, 2.4), "look": Vector3(0.0, tp_look_height, 0.0)}


func _compute_side_view_pose() -> Dictionary:
	var mid_x: float = 0.0
	var mid_z: float = 0.0
	var dist: float = 3.5

	if _has_valid_targets():
		var p1_pos: Vector3 = _p1.global_position
		var p2_pos: Vector3 = _p2.global_position
		mid_x = clampf((p1_pos.x + p2_pos.x) * 0.5 + _lead_offset.x, min_x, max_x)
		mid_z = (p1_pos.z + p2_pos.z) * 0.5
		dist = Vector2(p1_pos.x - p2_pos.x, p1_pos.z - p2_pos.z).length()
	elif _p1 != null and is_instance_valid(_p1):
		mid_x = clampf(_p1.global_position.x + _lead_offset.x, min_x, max_x)
		mid_z = _p1.global_position.z
	elif _p2 != null and is_instance_valid(_p2):
		mid_x = clampf(_p2.global_position.x + _lead_offset.x, min_x, max_x)
		mid_z = _p2.global_position.z

	var target_z: float = clampf(7.2 + dist * 0.45 + mid_z * 0.5, min_z, max_z)
	var pos := Vector3(mid_x, 2.0 + _jump_y * jump_pos_scale, target_z)
	var look := Vector3(mid_x, 1.35 + _jump_y * jump_look_scale, mid_z + _lead_offset.z * 0.35)
	return {"pos": pos, "look": look}


func _is_toggle_pressed() -> bool:
	if Input.is_physical_key_pressed(KEY_V) or Input.is_key_pressed(KEY_V):
		return true
	for joy_id in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_RIGHT_STICK):
			return true
	return false


func _get_mode_label(mode: CamMode) -> String:
	if mode == CamMode.THIRD_PERSON:
		return "3RD-PERSON FOLLOW"
	return "ARCADE SIDE VIEW"


func _has_valid_targets() -> bool:
	return _p1 != null and _p2 != null and is_instance_valid(_p1) and is_instance_valid(_p2)
