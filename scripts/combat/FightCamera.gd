class_name FightCamera
extends Camera3D

@export var min_x: float = -3.2
@export var max_x: float = 3.2
@export var min_z: float = 7.8
@export var max_z: float = 12.5
@export var follow_speed: float = 7.5
@export var shake_decay: float = 3.6
@export var max_shake_offset: float = 0.42

var _p1: Node3D = null
var _p2: Node3D = null

var _shake: float = 0.0
var _shake_time: float = 0.0
var _base_pos: Vector3 = Vector3(0.0, 2.05, 8.8)

var _hitstop_active: bool = false
var _hitstop_end_ms: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_base_pos = global_position


func _exit_tree() -> void:
	if _hitstop_active:
		_hitstop_active = false
		Engine.time_scale = 1.0


func set_targets(p1: Node3D, p2: Node3D) -> void:
	_p1 = p1
	_p2 = p2
	if _has_valid_targets():
		var mid_x: float = clampf((_p1.global_position.x + _p2.global_position.x) * 0.5, min_x, max_x)
		var mid_y: float = (_p1.global_position.y + _p2.global_position.y) * 0.5
		var dist: float = absf(_p1.global_position.x - _p2.global_position.x)
		var target_z: float = clampf(7.2 + dist * 0.45, min_z, max_z)
		_base_pos = Vector3(mid_x, 2.0 + mid_y * 0.35, target_z)
		global_position = _base_pos
		look_at(Vector3(mid_x, 1.35 + mid_y * 0.35, 0.0), Vector3.UP)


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

	var unscaled_delta: float = delta
	if Engine.time_scale > 0.001 and Engine.time_scale < 0.999:
		unscaled_delta = clampf(delta / Engine.time_scale, 0.0, 0.05)
	else:
		unscaled_delta = clampf(delta, 0.0, 0.05)

	var mid_x: float = 0.0
	var mid_y: float = 0.0
	var dist: float = 3.5

	if _has_valid_targets():
		mid_x = clampf((_p1.global_position.x + _p2.global_position.x) * 0.5, min_x, max_x)
		mid_y = (_p1.global_position.y + _p2.global_position.y) * 0.5
		dist = absf(_p1.global_position.x - _p2.global_position.x)
	elif _p1 != null and is_instance_valid(_p1):
		mid_x = clampf(_p1.global_position.x, min_x, max_x)
		mid_y = _p1.global_position.y
	elif _p2 != null and is_instance_valid(_p2):
		mid_x = clampf(_p2.global_position.x, min_x, max_x)
		mid_y = _p2.global_position.y

	var target_z: float = clampf(7.2 + dist * 0.45, min_z, max_z)
	var target_pos := Vector3(mid_x, 2.0 + mid_y * 0.35, target_z)
	var blend: float = 1.0 - exp(-follow_speed * unscaled_delta)
	_base_pos = _base_pos.lerp(target_pos, blend)

	# Decaying dramatic camera shake
	var shake_offset := Vector3.ZERO
	if _shake > 0.001:
		_shake_time += unscaled_delta * 55.0
		var intensity: float = _shake * _shake * max_shake_offset
		shake_offset.x = (sin(_shake_time * 1.7) * 0.6 + _rng.randf_range(-0.4, 0.4)) * intensity
		shake_offset.y = (cos(_shake_time * 2.3) * 0.6 + _rng.randf_range(-0.4, 0.4)) * intensity
		shake_offset.z = sin(_shake_time * 3.1) * intensity * 0.25
		_shake = maxf(0.0, _shake - shake_decay * unscaled_delta)
	else:
		_shake = 0.0

	global_position = _base_pos + shake_offset

	var look_target := Vector3(mid_x, 1.35 + mid_y * 0.35, 0.0) + shake_offset * 0.35
	look_at(look_target, Vector3.UP)


func _has_valid_targets() -> bool:
	return _p1 != null and _p2 != null and is_instance_valid(_p1) and is_instance_valid(_p2)
