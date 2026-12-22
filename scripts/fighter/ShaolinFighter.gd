class_name ShaolinFighter
extends CharacterBody3D

# --- Exports (contract) ---
@export var player_id: int = 1
@export var fighter_name: String = "Master Liang"
@export var robe_color: Color = Color(0.95, 0.55, 0.1)
@export var sash_color: Color = Color(0.75, 0.12, 0.12)
@export var chi_color: Color = Color(1.0, 0.78, 0.2)
@export var is_ai: bool = false
@export var weapon_id: String = "fists"
@export var joy_device: int = 0
@export var camera_ref: Camera3D = null

# --- Public State Properties (contract) ---
var max_health: float = 100.0
var health: float = 100.0
var max_chi: float = 100.0
var chi: float = 25.0
var facing: int = 1
var combo_count: int = 0
var opponent: ShaolinFighter = null
var can_act: bool = false

# --- Signals (contract) ---
signal health_changed(player_id: int, health: float, max_health: float)
signal chi_changed(player_id: int, chi: float, max_chi: float)
signal hit_landed(attacker_id: int, defender_id: int, damage: float, blocked: bool, heavy: bool, hit_pos: Vector3, combo: int)
signal ko_occurred(loser_id: int)

# --- Constants ---
const CHI_PROJECTILE_SCRIPT := preload("res://scripts/fighter/ChiProjectile.gd")
const COMBAT_VFX := preload("res://scripts/fx/CombatVFX.gd")

const GRAVITY: float = 31.0
const MOVE_SPEED: float = 6.4
const ACCEL: float = 52.0
const DECEL: float = 44.0
const AIR_ACCEL: float = 24.0
const INPUT_BUFFER_TIME: float = 0.16
const JUMP_BUFFER_TIME: float = 0.12
const COYOTE_TIME: float = 0.09
const DASH_SPEED: float = 14.0
const DASH_DURATION: float = 0.24
const DASH_COOLDOWN: float = 0.28
const DODGE_IFRAME_DURATION: float = 0.20
const DOUBLE_TAP_WINDOW: float = 0.24
const JUMP_VELOCITY: float = 11.2
const STAGE_MIN_X: float = -7.5
const STAGE_MAX_X: float = 7.5
const STAGE_MIN_Z: float = -2.8
const STAGE_MAX_Z: float = 3.4
const SPECIAL_CHI_COST: float = 40.0
const JOY_DEADZONE: float = 0.22
const JOY_TRIGGER_THRESHOLD: float = 0.35
const BASE_WEAPON_RANGE: float = 1.95
const INTRO_DURATION: float = 1.45

enum State {
	IDLE,
	WALK,
	DASH,
	JUMP,
	BLOCK,
	LIGHT_1,
	LIGHT_2,
	LIGHT_3,
	AIR_KICK,
	HEAVY,
	LOW_SWEEP,
	UPPERCUT,
	SPECIAL,
	HITSTUN,
	KO,
	INTRO,
	VICTORY,
}

# --- Combat State ---
var _state: State = State.IDLE
var _state_time: float = 0.0
var _anim_time: float = 0.0
var _hitstun_duration: float = 0.0
var _attack_has_hit: bool = false
var _swing_vfx_spawned: bool = false
var _chi_aura_active: bool = false
var _projectile_spawned: bool = false
var _queued_light: bool = false
var _queued_heavy: bool = false
var _buffered_action: String = ""
var _buffer_timer: float = 0.0
var _move_lean := Vector2.ZERO
var _air_kick_heavy: bool = false
var _hit_flash_timer: float = 0.0
var _shield_flash_timer: float = 0.0
var _ko_settled: bool = false
var _knockdown_dir: Vector3 = Vector3.LEFT
var _dash_dir: int = 1
var _dash_vec: Vector3 = Vector3.RIGHT
var _facing_dir: Vector3 = Vector3.RIGHT
var _dash_cooldown: float = 0.0
var _iframe_timer: float = 0.0
var _dash_dust_spawned: bool = false
var _tap_left_timer: float = 0.0
var _tap_right_timer: float = 0.0
var _tap_fwd_timer: float = 0.0
var _tap_back_timer: float = 0.0
var _coyote_timer: float = 0.0
var _run_timer: float = 0.0
var _walk_cycle: float = 0.0
var _land_squash: float = 0.0
var _was_on_floor: bool = true
var _weapon_stats: Dictionary = {
	"id": "fists",
	"name": "Iron Fist",
	"range": 1.95,
	"speed": 1.08,
	"damage": 1.0,
	"knockback": 1.0,
	"dual": false,
}

# --- DualSense & Keyboard Edge State ---
var _prev_joy_buttons: Dictionary = {}
var _curr_joy_buttons: Dictionary = {}
var _prev_r2_down: bool = false
var _left_shift_just_pressed: bool = false
var _right_shift_just_pressed: bool = false

# --- AI Input Buffer ---
var _ai_move_dir: float = 0.0
var _ai_strafe_dir: float = 0.0
var _ai_dodge: bool = false
var _ai_jump: bool = false
var _ai_block: bool = false
var _ai_light: bool = false
var _ai_heavy: bool = false
var _ai_special: bool = false

# --- Procedural Rig Nodes ---
var _visual_root: Node3D = null
var _hips: Node3D = null
var _torso: Node3D = null
var _head: Node3D = null
var _left_arm: Node3D = null
var _left_elbow: Node3D = null
var _left_hand_socket: Node3D = null
var _left_weapon_node: Node3D = null
var _right_arm: Node3D = null
var _right_elbow: Node3D = null
var _right_hand_socket: Node3D = null
var _right_weapon_node: Node3D = null
var _left_leg: Node3D = null
var _left_knee: Node3D = null
var _right_leg: Node3D = null
var _right_knee: Node3D = null
var _sash_tail_a: Node3D = null
var _sash_tail_b: Node3D = null
var _sash_front_flap: Node3D = null
var _ponytail_upper: Node3D = null
var _ponytail_lower: Node3D = null
var _pony_rot_a := Vector2.ZERO
var _pony_vel_a := Vector2.ZERO
var _pony_rot_b := Vector2.ZERO
var _pony_vel_b := Vector2.ZERO
var _prev_visual_yaw: float = 0.0
var _contact_shadow: MeshInstance3D = null
var _contact_shadow_mat: StandardMaterial3D = null

var _body_meshes: Array[MeshInstance3D] = []
var _hit_flash_mat: StandardMaterial3D = null
var _ps1_mat_script: Variant = null


static func get_weapon_list() -> Array[Dictionary]:
	return [
		{
			"id": "fists",
			"name": "Iron Fist",
			"range": 1.95,
			"speed": 1.08,
			"damage": 1.0,
			"knockback": 1.0,
			"dual": false,
		},
		{
			"id": "staff",
			"name": "Bo Staff",
			"range": 2.75,
			"speed": 0.95,
			"damage": 1.08,
			"knockback": 1.28,
			"dual": false,
		},
		{
			"id": "saber",
			"name": "Twin Dao Sabers",
			"range": 2.25,
			"speed": 1.18,
			"damage": 1.12,
			"knockback": 1.02,
			"dual": true,
		},
		{
			"id": "guandao",
			"name": "Guan Dao",
			"range": 3.05,
			"speed": 0.82,
			"damage": 1.32,
			"knockback": 1.36,
			"dual": false,
		},
	]


func set_weapon(id: String) -> void:
	var list: Array[Dictionary] = get_weapon_list()
	var chosen: Dictionary = list[0]
	for entry in list:
		if String(entry["id"]) == id:
			chosen = entry
			break
	weapon_id = String(chosen["id"])
	_weapon_stats = chosen.duplicate()
	if _right_hand_socket != null and _left_hand_socket != null:
		_rebuild_weapons()


func _ready() -> void:
	facing = 1 if player_id == 1 else -1
	_facing_dir = Vector3(float(facing), 0.0, 0.0)
	_build_visual_rig()
	set_weapon(weapon_id)
	_visual_root.rotation.y = atan2(-_facing_dir.z, _facing_dir.x)
	_prev_visual_yaw = _visual_root.rotation.y
	global_position.z = clampf(global_position.z, STAGE_MIN_Z, STAGE_MAX_Z)
	health_changed.emit(player_id, health, max_health)
	chi_changed.emit(player_id, chi, max_chi)


func _input(event: InputEvent) -> void:
	if is_ai:
		return
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_SHIFT:
			if key_ev.location == KEY_LOCATION_RIGHT:
				_right_shift_just_pressed = true
			else:
				_left_shift_just_pressed = true


# --- Public API (contract) ---

func reset_for_round(spawn_pos: Vector3, face_dir: int) -> void:
	global_position = Vector3(
		clampf(spawn_pos.x, STAGE_MIN_X, STAGE_MAX_X),
		spawn_pos.y,
		clampf(spawn_pos.z, STAGE_MIN_Z, STAGE_MAX_Z)
	)
	velocity = Vector3.ZERO
	facing = 1 if face_dir >= 0 else -1
	_facing_dir = Vector3(float(facing), 0.0, 0.0)
	health = max_health
	chi = 25.0
	combo_count = 0
	can_act = false
	_state = State.IDLE
	_state_time = 0.0
	_hitstun_duration = 0.0
	_attack_has_hit = false
	_swing_vfx_spawned = false
	_chi_aura_active = false
	_projectile_spawned = false
	_queued_light = false
	_queued_heavy = false
	_buffered_action = ""
	_buffer_timer = 0.0
	_move_lean = Vector2.ZERO
	_air_kick_heavy = false
	_hit_flash_timer = 0.0
	_shield_flash_timer = 0.0
	_ko_settled = false
	_dash_dir = facing
	_dash_vec = _facing_dir
	_dash_cooldown = 0.0
	_iframe_timer = 0.0
	_dash_dust_spawned = false
	_tap_left_timer = 0.0
	_tap_right_timer = 0.0
	_tap_fwd_timer = 0.0
	_tap_back_timer = 0.0
	_coyote_timer = 0.0
	_run_timer = 0.0
	_walk_cycle = 0.0
	_land_squash = 0.0
	_was_on_floor = true
	_left_shift_just_pressed = false
	_right_shift_just_pressed = false
	_clear_ai_triggers()
	_set_hit_flash(false)

	_pony_rot_a = Vector2.ZERO
	_pony_vel_a = Vector2.ZERO
	_pony_rot_b = Vector2.ZERO
	_pony_vel_b = Vector2.ZERO
	_prev_visual_yaw = atan2(-_facing_dir.z, _facing_dir.x)
	if _ponytail_upper != null:
		_ponytail_upper.rotation = Vector3.ZERO
	if _ponytail_lower != null:
		_ponytail_lower.rotation = Vector3.ZERO

	if _visual_root != null:
		_visual_root.rotation = Vector3(0.0, atan2(-_facing_dir.z, _facing_dir.x), 0.0)
		_visual_root.position = Vector3.ZERO
	COMBAT_VFX.set_chi_aura(self, false, chi_color)
	if _contact_shadow != null:
		_contact_shadow.global_position = Vector3(global_position.x, 0.015, global_position.z)
		_contact_shadow.scale = Vector3.ONE

	health_changed.emit(player_id, health, max_health)
	chi_changed.emit(player_id, chi, max_chi)


func set_ai_input(
	move_dir: float,
	jump: bool,
	block: bool,
	light: bool,
	heavy: bool,
	special: bool,
	strafe_dir: float = 0.0,
	dodge: bool = false
) -> void:
	_ai_move_dir = clampf(move_dir, -1.0, 1.0)
	_ai_strafe_dir = clampf(strafe_dir, -1.0, 1.0)
	_ai_block = block
	if dodge:
		_ai_dodge = true
	if jump:
		_ai_jump = true
	if light:
		_ai_light = true
	if heavy:
		_ai_heavy = true
	if special:
		_ai_special = true


func apply_hit(damage: float, knockback: Vector3, hitstun: float, is_heavy: bool, attacker: ShaolinFighter, hit_pos: Vector3) -> void:
	if _state == State.KO or _iframe_timer > 0.0:
		return

	var blocked: bool = is_blocking()
	var actual_damage: float = damage * 0.25 if blocked else damage
	var spawn_pos: Vector3 = hit_pos

	health = maxf(0.0, health - actual_damage)
	health_changed.emit(player_id, health, max_health)

	if blocked:
		_shield_flash_timer = 0.2
		_add_chi(10.0 if is_heavy else 6.0)
		velocity.x = knockback.x * 0.35
		velocity.z = knockback.z * 0.35
		velocity.y = maxf(velocity.y, 0.0)
		_state_time = 0.0
		_hitstun_duration = maxf(0.08, hitstun * 0.42)
		COMBAT_VFX.spawn_block_sparks(get_parent(), spawn_pos, -_facing_dir, false)
		var attacker_id: int = attacker.player_id if attacker != null else 0
		if attacker != null:
			attacker.combo_count = 0
		hit_landed.emit(attacker_id, player_id, actual_damage, true, is_heavy, spawn_pos, 0)
		return

	# Clean hit
	var atk_combo: int = 1
	var attacker_id: int = 0
	if attacker != null:
		attacker_id = attacker.player_id
		attacker.combo_count += 1
		atk_combo = attacker.combo_count

	_hit_flash_timer = 0.14
	_set_hit_flash(true)
	_queued_light = false
	_queued_heavy = false
	_buffered_action = ""
	_buffer_timer = 0.0
	_attack_has_hit = true
	var spark_color: Color = Color(1.0, 0.85, 0.25) if is_heavy else Color(1.0, 0.96, 0.72)
	COMBAT_VFX.spawn_hit_spark(get_parent(), spawn_pos, is_heavy, float(facing), spark_color)

	if health <= 0.0:
		_state = State.KO
		_state_time = 0.0
		var kb_flat := Vector3(knockback.x, 0.0, knockback.z)
		_knockdown_dir = kb_flat.normalized() if kb_flat.length_squared() > 0.01 else -_facing_dir
		var launch_spd: float = maxf(4.8, kb_flat.length())
		velocity = Vector3(_knockdown_dir.x * launch_spd, maxf(4.6, knockback.y), _knockdown_dir.z * launch_spd)
		if attacker != null:
			attacker.combo_count = atk_combo
		hit_landed.emit(attacker_id, player_id, actual_damage, false, is_heavy, spawn_pos, atk_combo)
		ko_occurred.emit(player_id)
		return

	_state = State.HITSTUN
	_state_time = 0.0
	_hitstun_duration = maxf(0.14, hitstun)
	velocity.x = knockback.x
	velocity.z = knockback.z
	if knockback.y > 0.5:
		velocity.y = knockback.y
	hit_landed.emit(attacker_id, player_id, actual_damage, false, is_heavy, spawn_pos, atk_combo)


func is_attacking() -> bool:
	return _state in [State.LIGHT_1, State.LIGHT_2, State.LIGHT_3, State.AIR_KICK, State.HEAVY, State.LOW_SWEEP, State.UPPERCUT, State.SPECIAL]


func is_blocking() -> bool:
	return _state == State.BLOCK


func is_stunned() -> bool:
	return _state == State.HITSTUN


func is_ko() -> bool:
	return _state == State.KO


func is_invulnerable() -> bool:
	return _iframe_timer > 0.0


func play_intro() -> void:
	if _state == State.KO:
		return
	_state = State.INTRO
	_state_time = 0.0
	velocity = Vector3.ZERO
	_queued_light = false
	_queued_heavy = false
	_buffered_action = ""
	_buffer_timer = 0.0
	_update_facing_opponent()


func play_victory() -> void:
	if _state == State.KO:
		return
	_state = State.VICTORY
	_state_time = 0.0
	velocity = Vector3.ZERO
	_queued_light = false
	_queued_heavy = false
	_buffered_action = ""
	_buffer_timer = 0.0
	_update_facing_opponent()


# --- Physics & Combat Loop ---

func _physics_process(delta: float) -> void:
	_state_time += delta

	# Timers for flash effects, i-frames & dash double-tap windows
	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_flash_timer <= 0.0:
			_set_hit_flash(false)
	if _shield_flash_timer > 0.0:
		_shield_flash_timer -= delta
	if _dash_cooldown > 0.0:
		_dash_cooldown -= delta
	if _iframe_timer > 0.0:
		_iframe_timer = maxf(0.0, _iframe_timer - delta)
	if _tap_left_timer > 0.0:
		_tap_left_timer -= delta
	if _tap_right_timer > 0.0:
		_tap_right_timer -= delta
	if _tap_fwd_timer > 0.0:
		_tap_fwd_timer -= delta
	if _tap_back_timer > 0.0:
		_tap_back_timer -= delta
	if is_on_floor():
		_coyote_timer = COYOTE_TIME
	elif _coyote_timer > 0.0:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
	if _buffer_timer > 0.0:
		_buffer_timer -= delta
		if _buffer_timer <= 0.0:
			_buffer_timer = 0.0
			_buffered_action = ""

	# Snapshot DualSense buttons for edge detection
	_update_joy_buttons()
	var joy_connected: bool = (not is_ai) and joy_device >= 0 and Input.get_connected_joypads().has(joy_device)

	# Read input
	var move_vec := Vector3.ZERO
	var jump_pressed: bool = false
	var block_held: bool = false
	var down_held: bool = false
	var light_pressed: bool = false
	var heavy_pressed: bool = false
	var special_pressed: bool = false
	var dodge_requested: bool = false
	var dodge_dir := Vector3.ZERO

	if can_act and _state != State.KO:
		if is_ai:
			move_vec = Vector3(_ai_move_dir, 0.0, _ai_strafe_dir)
			if move_vec.length() > 1.0:
				move_vec = move_vec.normalized()
			jump_pressed = _ai_jump
			block_held = _ai_block
			light_pressed = _ai_light
			heavy_pressed = _ai_heavy
			special_pressed = _ai_special
			if _ai_dodge and _dash_cooldown <= 0.0:
				dodge_requested = true
				dodge_dir = move_vec.normalized() if move_vec.length_squared() > 0.04 else _facing_dir
		else:
			var prefix: String = "p1_" if player_id == 1 else "p2_"
			var input_right: float = 0.0
			var input_fwd: float = 0.0
			if _action_pressed(prefix + "left"):
				input_right -= 1.0
			if _action_pressed(prefix + "right"):
				input_right += 1.0
			if _action_pressed(prefix + "forward") or _action_pressed(prefix + "up"):
				input_fwd += 1.0
			if _action_pressed(prefix + "back") or _action_pressed(prefix + "down"):
				input_fwd -= 1.0
			# Optional keyboard sidestep keys (Q/E for P1) when not mapped
			if player_id == 1:
				if Input.is_physical_key_pressed(KEY_Q):
					input_fwd += 1.0
				if Input.is_physical_key_pressed(KEY_E):
					input_fwd -= 1.0

			# Normalize diagonal keyboard input so diagonals aren't 1.41x faster
			var kb_vec := Vector2(input_right, input_fwd)
			if kb_vec.length() > 1.0:
				kb_vec = kb_vec.normalized()
				input_right = kb_vec.x
				input_fwd = kb_vec.y

			# Double-tap dash detection on keyboard left/right/forward/back
			if _action_just_pressed(prefix + "left"):
				if _tap_left_timer > 0.0 and _dash_cooldown <= 0.0:
					dodge_requested = true
					dodge_dir = _input_to_world_move(-1.0, 0.0)
					_tap_left_timer = 0.0
				else:
					_tap_left_timer = DOUBLE_TAP_WINDOW
					_tap_right_timer = 0.0
					_tap_fwd_timer = 0.0
					_tap_back_timer = 0.0
			if _action_just_pressed(prefix + "right"):
				if _tap_right_timer > 0.0 and _dash_cooldown <= 0.0:
					dodge_requested = true
					dodge_dir = _input_to_world_move(1.0, 0.0)
					_tap_right_timer = 0.0
				else:
					_tap_right_timer = DOUBLE_TAP_WINDOW
					_tap_left_timer = 0.0
					_tap_fwd_timer = 0.0
					_tap_back_timer = 0.0
			if _action_just_pressed(prefix + "forward") or _action_just_pressed(prefix + "up"):
				if _tap_fwd_timer > 0.0 and _dash_cooldown <= 0.0:
					dodge_requested = true
					dodge_dir = _input_to_world_move(0.0, 1.0)
					_tap_fwd_timer = 0.0
				else:
					_tap_fwd_timer = DOUBLE_TAP_WINDOW
					_tap_left_timer = 0.0
					_tap_right_timer = 0.0
					_tap_back_timer = 0.0
			if _action_just_pressed(prefix + "back") or _action_just_pressed(prefix + "down"):
				if _tap_back_timer > 0.0 and _dash_cooldown <= 0.0:
					dodge_requested = true
					dodge_dir = _input_to_world_move(0.0, -1.0)
					_tap_back_timer = 0.0
				else:
					_tap_back_timer = DOUBLE_TAP_WINDOW
					_tap_left_timer = 0.0
					_tap_right_timer = 0.0
					_tap_fwd_timer = 0.0

			jump_pressed = _action_just_pressed(prefix + "jump")
			block_held = _action_pressed(prefix + "block")
			down_held = _action_pressed(prefix + "down") or _action_pressed(prefix + "back")
			light_pressed = _action_just_pressed(prefix + "light")
			heavy_pressed = _action_just_pressed(prefix + "heavy")
			special_pressed = _action_just_pressed(prefix + "special")

			# Keyboard Dodge Roll: Shift (P1) / Right Shift (P2)
			var shift_dash: bool = _left_shift_just_pressed if player_id == 1 else _right_shift_just_pressed
			if shift_dash and _dash_cooldown <= 0.0:
				dodge_requested = true

			# Native PS5 DualSense Controller Support
			if joy_connected:
				var lx: float = Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_X)
				var ly: float = Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_Y)
				var stick := Vector2(lx, ly)
				var stick_mag: float = stick.length()
				if stick_mag < JOY_DEADZONE:
					lx = 0.0
					ly = 0.0
				else:
					var rescaled: float = clampf((stick_mag - JOY_DEADZONE) / (1.0 - JOY_DEADZONE), 0.0, 1.0)
					var stick_dir: Vector2 = stick / stick_mag
					lx = stick_dir.x * rescaled
					ly = stick_dir.y * rescaled
				if _joy_pressed(JOY_BUTTON_DPAD_LEFT):
					lx = -1.0
				if _joy_pressed(JOY_BUTTON_DPAD_RIGHT):
					lx = 1.0
				if _joy_pressed(JOY_BUTTON_DPAD_UP):
					ly = -1.0
				if _joy_pressed(JOY_BUTTON_DPAD_DOWN):
					ly = 1.0
					down_held = true
				if Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_Y) > 0.55:
					down_held = true
				if absf(lx) > 0.01:
					input_right = clampf(input_right + lx, -1.0, 1.0)
				if absf(ly) > 0.01:
					input_fwd = clampf(input_fwd - ly, -1.0, 1.0)

				# Cross = Jump, Circle = Dodge Roll, Square = Light, Triangle = Heavy
				if _joy_just_pressed(JOY_BUTTON_A):
					jump_pressed = true
				if _joy_just_pressed(JOY_BUTTON_B) and _dash_cooldown <= 0.0:
					dodge_requested = true
				if _joy_just_pressed(JOY_BUTTON_X):
					light_pressed = true
				if _joy_just_pressed(JOY_BUTTON_Y):
					heavy_pressed = true

				# L1 or L2 = Block
				var l2_down: bool = Input.get_joy_axis(joy_device, JOY_AXIS_TRIGGER_LEFT) > JOY_TRIGGER_THRESHOLD
				if _joy_pressed(JOY_BUTTON_LEFT_SHOULDER) or l2_down:
					block_held = true

				# R1 or R2 = Chi Wave Special
				var r2_down: bool = Input.get_joy_axis(joy_device, JOY_AXIS_TRIGGER_RIGHT) > JOY_TRIGGER_THRESHOLD
				var r2_just: bool = r2_down and not _prev_r2_down
				if _joy_just_pressed(JOY_BUTTON_RIGHT_SHOULDER) or r2_just:
					special_pressed = true
				_prev_r2_down = r2_down
			else:
				_prev_r2_down = false

			move_vec = _input_to_world_move(input_right, input_fwd)
			if dodge_requested and dodge_dir.length_squared() < 0.01:
				dodge_dir = move_vec.normalized() if move_vec.length_squared() > 0.04 else _facing_dir

	_left_shift_just_pressed = false
	_right_shift_just_pressed = false
	_clear_ai_triggers()

	# Record fresh inputs into the 0.16s input buffer so combos chain seamlessly
	if can_act and _state != State.KO:
		if special_pressed:
			_buffer_input("special")
		elif (block_held or down_held) and heavy_pressed:
			_buffer_input("uppercut")
		elif (block_held or down_held) and light_pressed:
			_buffer_input("sweep")
		elif heavy_pressed:
			_buffer_input("heavy")
		elif light_pressed:
			_buffer_input("light")
		elif dodge_requested:
			_buffer_input("dodge")
		elif jump_pressed:
			_buffer_input("jump", JUMP_BUFFER_TIME)

	# Weapon speed multiplier scales attack frame timings
	var w_spd: float = maxf(0.5, float(_weapon_stats.get("speed", 1.0)))
	var w_inv_spd: float = 1.0 / w_spd
	var w_range: float = float(_weapon_stats.get("range", BASE_WEAPON_RANGE))
	var w_range_scale: float = w_range / BASE_WEAPON_RANGE
	var w_dmg: float = float(_weapon_stats.get("damage", 1.0))
	var w_kb: float = float(_weapon_stats.get("knockback", 1.0))

	# Gravity
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	# State machine
	match _state:
		State.IDLE, State.WALK, State.BLOCK:
			_update_facing_opponent()
			var buf_special: bool = special_pressed or _buffered_action == "special"
			var buf_uppercut: bool = ((block_held or down_held) and heavy_pressed) or _buffered_action == "uppercut"
			var buf_sweep: bool = ((block_held or down_held) and light_pressed) or _buffered_action == "sweep"
			var buf_heavy: bool = heavy_pressed or _buffered_action == "heavy"
			var buf_light: bool = light_pressed or _buffered_action == "light"
			var buf_dodge: bool = dodge_requested or (_buffered_action == "dodge" and _dash_cooldown <= 0.0)
			if buf_special and chi >= SPECIAL_CHI_COST and is_on_floor():
				_clear_input_buffer()
				_start_attack(State.SPECIAL)
			elif buf_uppercut and is_on_floor():
				_clear_input_buffer()
				_start_attack(State.UPPERCUT)
			elif buf_sweep and is_on_floor():
				_clear_input_buffer()
				_start_attack(State.LOW_SWEEP)
			elif buf_heavy and is_on_floor():
				_clear_input_buffer()
				_start_attack(State.HEAVY)
			elif buf_light:
				_clear_input_buffer()
				_start_attack(State.LIGHT_1)
			elif block_held and is_on_floor():
				_state = State.BLOCK
				_run_timer = 0.0
				velocity.x = move_toward(velocity.x, 0.0, DECEL * delta)
				velocity.z = move_toward(velocity.z, 0.0, DECEL * delta)
			elif (jump_pressed or _buffered_action == "jump") and (is_on_floor() or _coyote_timer > 0.0):
				_clear_input_buffer()
				_coyote_timer = 0.0
				_run_timer = 0.0
				_state = State.JUMP
				_state_time = 0.0
				velocity.y = JUMP_VELOCITY
				velocity.x = move_vec.x * MOVE_SPEED
				velocity.z = move_vec.z * MOVE_SPEED
				var puff_dir: Vector3 = -move_vec if move_vec.length() > 0.1 else Vector3.ZERO
				_spawn_dust_puff(global_position, puff_dir, 1.0)
			elif buf_dodge and is_on_floor():
				_clear_input_buffer()
				_run_timer = 0.0
				_start_dash(dodge_dir if dodge_dir.length_squared() > 0.01 else (move_vec.normalized() if move_vec.length_squared() > 0.04 else _facing_dir))
			elif move_vec.length() > 0.1:
				_state = State.WALK
				var move_len: float = move_vec.length()
				var move_dir: Vector3 = move_vec / move_len
				var fwd_dot: float = move_dir.dot(_facing_dir)
				var right_axis_m: Vector3 = _facing_dir.cross(Vector3.UP).normalized()
				var lat_dot: float = absf(move_dir.dot(right_axis_m))
				var dir_speed_mult: float = 0.96
				if fwd_dot > 0.35 and fwd_dot >= lat_dot:
					_run_timer += delta
					var run_blend: float = clampf((_run_timer - 0.35) / 0.28, 0.0, 1.0)
					dir_speed_mult = lerpf(1.08, 1.24, run_blend)
				elif fwd_dot < -0.35 and absf(fwd_dot) >= lat_dot:
					_run_timer = 0.0
					dir_speed_mult = 0.86
				else:
					_run_timer = 0.0
					dir_speed_mult = 0.96
				var target_spd: float = MOVE_SPEED * dir_speed_mult * minf(move_len, 1.0)
				velocity.x = move_toward(velocity.x, move_dir.x * target_spd, ACCEL * delta)
				velocity.z = move_toward(velocity.z, move_dir.z * target_spd, ACCEL * delta)
			else:
				_state = State.IDLE
				_run_timer = 0.0
				velocity.x = move_toward(velocity.x, 0.0, DECEL * delta)
				velocity.z = move_toward(velocity.z, 0.0, DECEL * delta)

		State.INTRO:
			_update_facing_opponent()
			velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 26.0 * delta)
			if _state_time >= INTRO_DURATION:
				_state = State.IDLE
				_state_time = 0.0
			elif can_act and (light_pressed or heavy_pressed or special_pressed or dodge_requested or jump_pressed or move_vec.length() > 0.2):
				_state = State.IDLE
				_state_time = 0.0

		State.VICTORY:
			velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 26.0 * delta)

		State.DASH:
			if not _dash_dust_spawned and _state_time >= 0.07:
				_dash_dust_spawned = true
				_spawn_dust_puff(global_position, -_dash_vec, 0.72)
			if _state_time >= 0.09:
				if (special_pressed or _buffered_action == "special") and chi >= SPECIAL_CHI_COST and is_on_floor():
					_clear_input_buffer()
					_start_attack(State.SPECIAL)
				elif (heavy_pressed or _buffered_action == "heavy") and is_on_floor():
					_clear_input_buffer()
					_start_attack(State.HEAVY)
				elif light_pressed or _buffered_action == "light":
					_clear_input_buffer()
					_start_attack(State.LIGHT_1)
				elif jump_pressed and is_on_floor():
					_clear_input_buffer()
					_state = State.JUMP
					_state_time = 0.0
					velocity.y = JUMP_VELOCITY
					velocity.x = _dash_vec.x * MOVE_SPEED * 1.15
					velocity.z = _dash_vec.z * MOVE_SPEED * 1.15
					_spawn_dust_puff(global_position, -_dash_vec, 1.05)
				elif block_held and is_on_floor():
					_state = State.BLOCK
					_state_time = 0.0
			if _state == State.DASH:
				var speed_fade: float = lerpf(1.0, 0.45, clampf(_state_time / DASH_DURATION, 0.0, 1.0))
				velocity.x = _dash_vec.x * DASH_SPEED * speed_fade
				velocity.z = _dash_vec.z * DASH_SPEED * speed_fade
				if _state_time >= DASH_DURATION:
					_state = State.IDLE if is_on_floor() else State.JUMP
					_state_time = 0.0

		State.JUMP:
			if (light_pressed or heavy_pressed or _buffered_action == "light" or _buffered_action == "heavy") and not is_attacking():
				_air_kick_heavy = heavy_pressed or _buffered_action == "heavy"
				_clear_input_buffer()
				_start_attack(State.AIR_KICK)
			else:
				velocity.x = move_toward(velocity.x, move_vec.x * MOVE_SPEED * 0.92, AIR_ACCEL * delta)
				velocity.z = move_toward(velocity.z, move_vec.z * MOVE_SPEED * 0.92, AIR_ACCEL * delta)
				if is_on_floor() and _state_time > 0.08:
					_state = State.IDLE
					_state_time = 0.0

		State.AIR_KICK:
			var kick_dmg: float = (12.5 if _air_kick_heavy else 8.5) * w_dmg
			var kick_reach: float = (2.02 if _air_kick_heavy else 1.88) * w_range_scale
			var kick_kb_spd: float = (5.6 if _air_kick_heavy else 3.8) * w_kb
			var kick_kb := Vector3(_facing_dir.x * kick_kb_spd, 2.8 if _air_kick_heavy else 1.6, _facing_dir.z * kick_kb_spd)
			var kick_stun: float = 0.40 if _air_kick_heavy else 0.30
			var kick_chi: float = 16.0 if _air_kick_heavy else 12.0
			_process_melee_active(0.05 * w_inv_spd, 0.34 * w_inv_spd, kick_dmg, kick_reach, 0.98, 0.90, kick_kb, kick_stun, _air_kick_heavy, kick_chi)
			if is_on_floor() and _state_time > 0.06:
				_state = State.IDLE
				_state_time = 0.0
			elif _state_time >= 0.46 * w_inv_spd:
				_state = State.JUMP
				_state_time = 0.0

		State.LIGHT_1:
			velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			if light_pressed or _buffered_action == "light":
				_queued_light = true
			if heavy_pressed or _buffered_action == "heavy":
				_queued_heavy = true
			var l1_kb: float = 2.3 * w_kb
			_process_melee_active(
				0.07 * w_inv_spd,
				0.16 * w_inv_spd,
				6.5 * w_dmg,
				1.68 * w_range_scale,
				1.25,
				0.78,
				Vector3(_facing_dir.x * l1_kb, 0.6, _facing_dir.z * l1_kb),
				0.25,
				false,
				12.0
			)
			if _queued_light and _state_time >= 0.17 * w_inv_spd:
				_clear_input_buffer()
				_start_attack(State.LIGHT_2)
			elif _queued_heavy and _state_time >= 0.20 * w_inv_spd:
				_clear_input_buffer()
				_start_attack(State.HEAVY)
			elif _buffered_action == "special" and chi >= SPECIAL_CHI_COST and is_on_floor() and _state_time >= 0.20 * w_inv_spd:
				_clear_input_buffer()
				_start_attack(State.SPECIAL)
			elif (dodge_requested or _buffered_action == "dodge") and _dash_cooldown <= 0.0 and is_on_floor() and (_attack_has_hit or _state_time > 0.16 * w_inv_spd):
				_clear_input_buffer()
				_start_dash(dodge_dir if dodge_dir.length_squared() > 0.01 else (move_vec.normalized() if move_vec.length_squared() > 0.04 else _facing_dir))
			elif block_held and is_on_floor() and (_attack_has_hit or _state_time > 0.16 * w_inv_spd):
				_clear_input_buffer()
				_state = State.BLOCK
				_state_time = 0.0
			elif _state_time >= 0.27 * w_inv_spd:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.LIGHT_2:
			if _state_time < 0.09 * w_inv_spd:
				velocity.x = move_toward(velocity.x, _facing_dir.x * 3.6, 22.0 * delta)
				velocity.z = move_toward(velocity.z, _facing_dir.z * 3.6, 22.0 * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			if light_pressed or _buffered_action == "light":
				_queued_light = true
			if heavy_pressed or _buffered_action == "heavy":
				_queued_heavy = true
			var l2_kb: float = 2.9 * w_kb
			_process_melee_active(
				0.08 * w_inv_spd,
				0.19 * w_inv_spd,
				8.0 * w_dmg,
				1.82 * w_range_scale,
				1.28,
				0.84,
				Vector3(_facing_dir.x * l2_kb, 1.0, _facing_dir.z * l2_kb),
				0.30,
				false,
				12.0
			)
			if _queued_light and _state_time >= 0.19 * w_inv_spd:
				_clear_input_buffer()
				_start_attack(State.LIGHT_3)
			elif _queued_heavy and _state_time >= 0.22 * w_inv_spd:
				_clear_input_buffer()
				_start_attack(State.HEAVY)
			elif _buffered_action == "special" and chi >= SPECIAL_CHI_COST and is_on_floor() and _state_time >= 0.22 * w_inv_spd:
				_clear_input_buffer()
				_start_attack(State.SPECIAL)
			elif (dodge_requested or _buffered_action == "dodge") and _dash_cooldown <= 0.0 and is_on_floor() and (_attack_has_hit or _state_time > 0.19 * w_inv_spd):
				_clear_input_buffer()
				_start_dash(dodge_dir if dodge_dir.length_squared() > 0.01 else (move_vec.normalized() if move_vec.length_squared() > 0.04 else _facing_dir))
			elif block_held and is_on_floor() and (_attack_has_hit or _state_time > 0.19 * w_inv_spd):
				_clear_input_buffer()
				_state = State.BLOCK
				_state_time = 0.0
			elif _state_time >= 0.31 * w_inv_spd:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.LIGHT_3:
			if _state_time < 0.14 * w_inv_spd:
				velocity.x = move_toward(velocity.x, _facing_dir.x * 4.4, 20.0 * delta)
				velocity.z = move_toward(velocity.z, _facing_dir.z * 4.4, 20.0 * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
			var l3_kb: float = 5.8 * w_kb
			_process_melee_active(
				0.13 * w_inv_spd,
				0.26 * w_inv_spd,
				11.5 * w_dmg,
				2.08 * w_range_scale,
				1.38,
				0.92,
				Vector3(_facing_dir.x * l3_kb, 3.6, _facing_dir.z * l3_kb),
				0.42,
				true,
				12.0
			)
			if (dodge_requested or _buffered_action == "dodge") and _dash_cooldown <= 0.0 and is_on_floor() and (_attack_has_hit or _state_time > 0.26 * w_inv_spd):
				_clear_input_buffer()
				_start_dash(dodge_dir if dodge_dir.length_squared() > 0.01 else (move_vec.normalized() if move_vec.length_squared() > 0.04 else _facing_dir))
			elif block_held and is_on_floor() and (_attack_has_hit or _state_time > 0.26 * w_inv_spd):
				_clear_input_buffer()
				_state = State.BLOCK
				_state_time = 0.0
			elif _state_time >= 0.44 * w_inv_spd:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.HEAVY:
			if _state_time < 0.18 * w_inv_spd:
				velocity.x = move_toward(velocity.x, _facing_dir.x * 5.0, 22.0 * delta)
				velocity.z = move_toward(velocity.z, _facing_dir.z * 5.0, 22.0 * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
			var h_kb: float = 7.2 * w_kb
			_process_melee_active(
				0.20 * w_inv_spd,
				0.35 * w_inv_spd,
				18.0 * w_dmg,
				2.18 * w_range_scale,
				1.18,
				0.96,
				Vector3(_facing_dir.x * h_kb, 3.4, _facing_dir.z * h_kb),
				0.48,
				true,
				18.0
			)
			if (dodge_requested or _buffered_action == "dodge") and _dash_cooldown <= 0.0 and is_on_floor() and (_attack_has_hit or _state_time > 0.35 * w_inv_spd):
				_clear_input_buffer()
				_start_dash(dodge_dir if dodge_dir.length_squared() > 0.01 else (move_vec.normalized() if move_vec.length_squared() > 0.04 else _facing_dir))
			elif block_held and is_on_floor() and (_attack_has_hit or _state_time > 0.35 * w_inv_spd):
				_clear_input_buffer()
				_state = State.BLOCK
				_state_time = 0.0
			elif _state_time >= 0.56 * w_inv_spd:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.LOW_SWEEP:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			var sw_kb: float = 6.2 * w_kb
			_process_melee_active(
				0.14 * w_inv_spd,
				0.30 * w_inv_spd,
				11.0 * w_dmg,
				2.12 * w_range_scale,
				0.48,
				1.05,
				Vector3(_facing_dir.x * sw_kb, 3.2, _facing_dir.z * sw_kb),
				0.44,
				true,
				14.0
			)
			if (dodge_requested or _buffered_action == "dodge") and _dash_cooldown <= 0.0 and is_on_floor() and (_attack_has_hit or _state_time > 0.30 * w_inv_spd):
				_clear_input_buffer()
				_start_dash(dodge_dir if dodge_dir.length_squared() > 0.01 else (move_vec.normalized() if move_vec.length_squared() > 0.04 else _facing_dir))
			elif block_held and is_on_floor() and (_attack_has_hit or _state_time > 0.30 * w_inv_spd):
				_clear_input_buffer()
				_state = State.BLOCK
				_state_time = 0.0
			elif _state_time >= 0.48 * w_inv_spd:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.UPPERCUT:
			if _state_time < 0.14 * w_inv_spd:
				velocity.x = move_toward(velocity.x, _facing_dir.x * 4.2, 22.0 * delta)
				velocity.z = move_toward(velocity.z, _facing_dir.z * 4.2, 22.0 * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			var up_kb: float = 3.6 * w_kb
			_process_melee_active(
				0.13 * w_inv_spd,
				0.28 * w_inv_spd,
				15.0 * w_dmg,
				1.96 * w_range_scale,
				1.38,
				0.94,
				Vector3(_facing_dir.x * up_kb, 8.6, _facing_dir.z * up_kb),
				0.52,
				true,
				16.0
			)
			if (dodge_requested or _buffered_action == "dodge") and _dash_cooldown <= 0.0 and is_on_floor() and (_attack_has_hit or _state_time > 0.28 * w_inv_spd):
				_clear_input_buffer()
				_start_dash(dodge_dir if dodge_dir.length_squared() > 0.01 else (move_vec.normalized() if move_vec.length_squared() > 0.04 else _facing_dir))
			elif block_held and is_on_floor() and (_attack_has_hit or _state_time > 0.28 * w_inv_spd):
				_clear_input_buffer()
				_state = State.BLOCK
				_state_time = 0.0
			elif _state_time >= 0.52 * w_inv_spd:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.SPECIAL:
			velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
			if not _projectile_spawned and _state_time >= 0.22:
				_projectile_spawned = true
				_spawn_chi_projectile()
			if _state_time >= 0.54:
				_state = State.IDLE
				_state_time = 0.0

		State.HITSTUN:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			if _state_time >= _hitstun_duration:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0
				if opponent != null and is_instance_valid(opponent):
					opponent.combo_count = 0

		State.KO:
			if is_on_floor() and _state_time > 0.2:
				velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
				if not _ko_settled:
					_ko_settled = true
					_spawn_hit_sparks(global_position + Vector3(0.0, 0.15, 0.0), Color(0.95, 0.88, 0.72), false)

	move_and_slide()

	# Landing dust puff & soft landing squash
	var on_floor_now: bool = is_on_floor()
	if not _was_on_floor and on_floor_now and _state != State.KO:
		_land_squash = 1.0
		_spawn_dust_puff(global_position, Vector3.ZERO, 1.15)
	_was_on_floor = on_floor_now

	# Prevent fighters overlapping awkwardly on the ground (full 3D XZ radial push)
	if opponent != null and is_instance_valid(opponent) and _state != State.KO and opponent._state != State.KO:
		var delta_xz := Vector2(global_position.x - opponent.global_position.x, global_position.z - opponent.global_position.z)
		var dist_xz: float = delta_xz.length()
		var dy: float = absf(global_position.y - opponent.global_position.y)
		if dist_xz < 0.78 and dy < 1.1:
			var push_dir: Vector2 = delta_xz / dist_xz if dist_xz > 0.001 else Vector2(1.0 if player_id == 2 else -1.0, 0.0)
			var overlap: float = (0.78 - dist_xz) * 0.5
			global_position.x += push_dir.x * overlap
			global_position.z += push_dir.y * overlap

	# 3D Arena bounds
	global_position.x = clampf(global_position.x, STAGE_MIN_X, STAGE_MAX_X)
	global_position.z = clampf(global_position.z, STAGE_MIN_Z, STAGE_MAX_Z)


func _start_dash(dir_vec: Vector3) -> void:
	_state = State.DASH
	_state_time = 0.0
	var flat := Vector3(dir_vec.x, 0.0, dir_vec.z)
	_dash_vec = flat.normalized() if flat.length_squared() > 0.01 else _facing_dir
	_dash_dir = 1 if _dash_vec.x >= 0.0 else -1
	_dash_cooldown = DASH_COOLDOWN
	_iframe_timer = DODGE_IFRAME_DURATION
	_dash_dust_spawned = false
	velocity.x = _dash_vec.x * DASH_SPEED
	velocity.z = _dash_vec.z * DASH_SPEED
	_spawn_dust_puff(global_position, -_dash_vec, 1.35)


func _start_attack(new_state: State) -> void:
	_update_facing_opponent()
	_state = new_state
	_state_time = 0.0
	_attack_has_hit = false
	_swing_vfx_spawned = false
	_queued_light = false
	_queued_heavy = false
	_projectile_spawned = false
	_run_timer = 0.0

	var lunge_scale: float = 1.0
	if opponent != null and is_instance_valid(opponent):
		var to_opp_xz := Vector2(opponent.global_position.x - global_position.x, opponent.global_position.z - global_position.z)
		var dist: float = to_opp_xz.length()
		if dist < 1.35:
			lunge_scale = clampf((dist - 0.72) / (1.35 - 0.72), 0.15, 1.0)

	match new_state:
		State.LIGHT_1:
			velocity.x = _facing_dir.x * 3.8 * lunge_scale
			velocity.z = _facing_dir.z * 3.8 * lunge_scale
		State.LIGHT_2:
			velocity.x = _facing_dir.x * 4.6 * lunge_scale
			velocity.z = _facing_dir.z * 4.6 * lunge_scale
			_spawn_dust_puff(global_position, -_facing_dir, 0.55)
		State.LIGHT_3:
			velocity.x = _facing_dir.x * 5.2 * lunge_scale
			velocity.z = _facing_dir.z * 5.2 * lunge_scale
			if is_on_floor():
				velocity.y = 3.2
			_spawn_dust_puff(global_position, -_facing_dir, 0.85)
		State.AIR_KICK:
			var air_spd: float = 7.2 if _air_kick_heavy else 6.4
			velocity.x = _facing_dir.x * air_spd
			velocity.z = _facing_dir.z * air_spd
			velocity.y = maxf(velocity.y, 1.9 if _air_kick_heavy else 1.4)
		State.HEAVY:
			velocity.x = _facing_dir.x * 6.0 * lunge_scale
			velocity.z = _facing_dir.z * 6.0 * lunge_scale
			_spawn_dust_puff(global_position, -_facing_dir, 0.95)
		State.LOW_SWEEP:
			velocity.x = _facing_dir.x * 5.2 * lunge_scale
			velocity.z = _facing_dir.z * 5.2 * lunge_scale
			_spawn_dust_puff(global_position, -_facing_dir, 0.9)
		State.UPPERCUT:
			velocity.x = _facing_dir.x * 6.0 * lunge_scale
			velocity.z = _facing_dir.z * 6.0 * lunge_scale
			if is_on_floor():
				velocity.y = 6.2
			_spawn_dust_puff(global_position, Vector3.ZERO, 1.1)
		State.SPECIAL:
			chi = maxf(0.0, chi - SPECIAL_CHI_COST)
			chi_changed.emit(player_id, chi, max_chi)
			velocity.x = 0.0
			velocity.z = 0.0


func _buffer_input(action_name: String, duration: float = INPUT_BUFFER_TIME) -> void:
	_buffered_action = action_name
	_buffer_timer = duration


func _clear_input_buffer() -> void:
	_buffered_action = ""
	_buffer_timer = 0.0


func _process_melee_active(
	start_t: float,
	end_t: float,
	damage: float,
	reach: float,
	height_y: float,
	radius: float,
	knockback: Vector3,
	hitstun: float,
	is_heavy: bool,
	chi_gain: float
) -> void:
	if _state_time < start_t or _state_time > end_t:
		return

	if not _swing_vfx_spawned:
		_swing_vfx_spawned = true
		var host: Node = get_parent()
		if host != null:
			var swing_origin: Vector3 = global_position + _facing_dir * (reach * 0.45) + Vector3(0.0, height_y, 0.0)
			var swing_dir: Vector3 = _facing_dir
			if _state == State.UPPERCUT:
				swing_dir = (_facing_dir * 0.65 + Vector3.UP * 0.76).normalized()
			elif _state == State.LOW_SWEEP:
				swing_dir = (_facing_dir * 0.92 + Vector3.DOWN * 0.25).normalized()
			COMBAT_VFX.spawn_swing_arc(host, swing_origin, swing_dir, is_heavy, chi_color.lightened(0.35))

	if _attack_has_hit:
		return
	if opponent == null or not is_instance_valid(opponent) or opponent.is_ko():
		return

	var strike_pos: Vector3 = global_position + _facing_dir * (reach * 0.65) + Vector3(0.0, height_y, 0.0)
	var opp_center: Vector3 = opponent.global_position + Vector3(0.0, 1.0, 0.0)

	# Generous 3D fighting-game cone / distance & height check
	var to_opp := Vector3(opponent.global_position.x - global_position.x, 0.0, opponent.global_position.z - global_position.z)
	var forward_dist: float = to_opp.dot(_facing_dir)
	var lateral_dist: float = (to_opp - _facing_dir * forward_dist).length()
	var dy: float = absf(opp_center.y - strike_pos.y)
	if forward_dist >= -0.25 and forward_dist <= reach and lateral_dist <= radius + 0.35 and dy <= radius + 0.55:
		_attack_has_hit = true
		var hit_pos: Vector3 = (strike_pos + opp_center) * 0.5
		var was_blocking: bool = opponent.is_blocking()
		var was_invuln: bool = opponent.is_invulnerable()
		opponent.apply_hit(damage, knockback, hitstun, is_heavy, self, hit_pos)
		if not was_blocking and not was_invuln:
			_add_chi(chi_gain)


func _spawn_chi_projectile() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var proj := CHI_PROJECTILE_SCRIPT.new()
	host.add_child(proj)
	proj.global_position = global_position + _facing_dir * 0.95 + Vector3(0.0, 1.18, 0.0)
	proj.setup(self, opponent, facing, chi_color, 16.0, _facing_dir)
	COMBAT_VFX.spawn_chi_burst(host, global_position, chi_color)
	_spawn_hit_sparks(proj.global_position, chi_color.lightened(0.3), true)


func _add_chi(amount: float) -> void:
	var new_chi: float = clampf(chi + amount, 0.0, max_chi)
	if not is_equal_approx(new_chi, chi):
		chi = new_chi
		chi_changed.emit(player_id, chi, max_chi)


func _update_facing_opponent() -> void:
	if opponent != null and is_instance_valid(opponent):
		var to_opp := Vector3(opponent.global_position.x - global_position.x, 0.0, opponent.global_position.z - global_position.z)
		if to_opp.length_squared() > 0.0064:
			_facing_dir = to_opp.normalized()
			facing = 1 if _facing_dir.x >= 0.0 else -1


func _input_to_world_move(input_right: float, input_fwd: float) -> Vector3:
	if absf(input_right) < 0.001 and absf(input_fwd) < 0.001:
		return Vector3.ZERO
	var cam: Camera3D = camera_ref
	if cam == null:
		var vp: Viewport = get_viewport()
		cam = vp.get_camera_3d() if vp != null else null
	var move_vec: Vector3
	if cam != null:
		var cam_fwd: Vector3 = -cam.global_transform.basis.z
		cam_fwd.y = 0.0
		cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.001 else Vector3.FORWARD
		var cam_right: Vector3 = cam.global_transform.basis.x
		cam_right.y = 0.0
		cam_right = cam_right.normalized() if cam_right.length_squared() > 0.001 else Vector3.RIGHT
		move_vec = cam_right * input_right + cam_fwd * input_fwd
	else:
		move_vec = Vector3(input_right, 0.0, -input_fwd)
	if move_vec.length() > 1.0:
		move_vec = move_vec.normalized()
	return move_vec


func _update_joy_buttons() -> void:
	_prev_joy_buttons = _curr_joy_buttons.duplicate()
	_curr_joy_buttons.clear()
	if is_ai or joy_device < 0 or not Input.get_connected_joypads().has(joy_device):
		return
	var btns: Array[int] = [
		JOY_BUTTON_A,
		JOY_BUTTON_B,
		JOY_BUTTON_X,
		JOY_BUTTON_Y,
		JOY_BUTTON_LEFT_SHOULDER,
		JOY_BUTTON_RIGHT_SHOULDER,
		JOY_BUTTON_DPAD_UP,
		JOY_BUTTON_DPAD_DOWN,
		JOY_BUTTON_DPAD_LEFT,
		JOY_BUTTON_DPAD_RIGHT,
	]
	for b in btns:
		_curr_joy_buttons[b] = Input.is_joy_button_pressed(joy_device, b)


func _joy_pressed(btn: int) -> bool:
	return bool(_curr_joy_buttons.get(btn, false))


func _joy_just_pressed(btn: int) -> bool:
	return bool(_curr_joy_buttons.get(btn, false)) and not bool(_prev_joy_buttons.get(btn, false))


func _clear_ai_triggers() -> void:
	_ai_jump = false
	_ai_dodge = false
	_ai_light = false
	_ai_heavy = false
	_ai_special = false


func _action_pressed(action_name: String) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_pressed(action_name)


func _action_just_pressed(action_name: String) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_just_pressed(action_name)


# --- Procedural 3D Angular PS1 Shaolin Monk Visual Rig ---

func _build_visual_rig() -> void:
	if ResourceLoader.exists("res://scripts/fx/PS1Materials.gd"):
		_ps1_mat_script = load("res://scripts/fx/PS1Materials.gd")

	_hit_flash_mat = StandardMaterial3D.new()
	_hit_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hit_flash_mat.albedo_color = Color(1.0, 0.98, 0.92)

	var robe_mat := _make_mat(robe_color, 0.88)
	var robe_dark_mat := _make_mat(robe_color.darkened(0.18), 0.90)
	var sash_mat := _make_mat(sash_color, 0.82)
	var skin_mat := _make_mat(Color(0.86, 0.65, 0.48), 0.74)
	var socket_mat := _make_mat(Color(0.60, 0.42, 0.30), 0.86)
	var brow_mat := _make_mat(Color(0.16, 0.12, 0.09), 0.76)
	var cream_mat := _make_mat(Color(0.92, 0.87, 0.75), 0.88)
	var shoe_mat := _make_mat(Color(0.12, 0.10, 0.09), 0.86)
	var bead_mat := _make_mat(Color(0.36, 0.20, 0.10), 0.62)
	var eye_mat := _make_mat(Color(0.08, 0.07, 0.06), 0.50)

	var monk_meshes: Dictionary = GLTFModelLoader.get_meshes("res://assets/models/shaolin_monk.glb")
	var use_monk_glb: bool = monk_meshes.has("TorsoMesh")
	var monk_mat_map: Dictionary = {}
	if use_monk_glb:
		monk_mat_map = {
			"Robe": PS1Materials.make_ps1_material(robe_color, "cloth", Vector2(2.0, 2.0)),
			"RobeDark": PS1Materials.make_ps1_material(robe_color.darkened(0.20), "cloth", Vector2(2.0, 2.0)),
			"Sash": PS1Materials.make_ps1_material(sash_color, "cloth", Vector2(2.0, 2.0)),
			"Skin": PS1Materials.make_ps1_material(Color(0.86, 0.65, 0.48), "skin", Vector2(1.5, 1.5)),
			"SkinShade": PS1Materials.make_ps1_material(Color(0.58, 0.40, 0.28), "skin", Vector2(1.5, 1.5)),
			"Cream": PS1Materials.make_ps1_material(Color(0.92, 0.87, 0.75), "cloth", Vector2(2.0, 2.0)),
			"Shoe": PS1Materials.make_ps1_material(Color(0.12, 0.10, 0.09), "cloth", Vector2(1.5, 1.5)),
			"Bead": PS1Materials.make_ps1_material(Color(0.36, 0.20, 0.10), "wood", Vector2(1.5, 1.5)),
			"Eye": eye_mat,
			"Brow": brow_mat,
			"Hair": PS1Materials.make_ps1_material(Color(0.11, 0.09, 0.08), "hair", Vector2(2.0, 2.0)),
			"Face": PS1Materials.make_ps1_material(Color.WHITE, "face", Vector2.ONE),
		}

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	# Hips root (pivot for stance height, lean, spin kicks & 360° dodge roll)
	_hips = Node3D.new()
	_hips.name = "Hips"
	_hips.position = Vector3(0.0, 0.86, 0.0)
	_visual_root.add_child(_hips)

	# Organic tapered front hanging cloth sash flap
	_sash_front_flap = Node3D.new()
	_sash_front_flap.name = "SashFrontFlap"
	_sash_front_flap.position = Vector3(0.152, 0.052, 0.0)
	_hips.add_child(_sash_front_flap)

	# Swaying tapered side/back sash tails
	_sash_tail_a = Node3D.new()
	_sash_tail_a.name = "SashTailA"
	_sash_tail_a.position = Vector3(-0.142, 0.056, 0.075)
	_hips.add_child(_sash_tail_a)

	_sash_tail_b = Node3D.new()
	_sash_tail_b.name = "SashTailB"
	_sash_tail_b.position = Vector3(-0.142, 0.056, -0.065)
	_hips.add_child(_sash_tail_b)

	# Broad V-Tapered Sculpted Martial-Artist Torso
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0.0, 0.09, 0.0)
	_hips.add_child(_torso)

	# Head pivot
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0.0, 0.56, 0.0)
	_torso.add_child(_head)

	# 2-segment spring-physics ponytail pivots
	_ponytail_upper = Node3D.new()
	_ponytail_upper.name = "PonytailUpper"
	_ponytail_upper.position = Vector3(-0.105, 0.215, 0.0)
	_head.add_child(_ponytail_upper)

	_ponytail_lower = Node3D.new()
	_ponytail_lower.name = "PonytailLower"
	_ponytail_lower.position = Vector3(-0.18, -0.06, 0.0)
	_ponytail_upper.add_child(_ponytail_lower)

	if use_monk_glb:
		_attach_monk_glb_part(_hips, monk_meshes, "HipsMesh", monk_mat_map, robe_dark_mat)
		_attach_monk_glb_part(_sash_front_flap, monk_meshes, "SashFrontMesh", monk_mat_map, sash_mat)
		_attach_monk_glb_part(_sash_tail_a, monk_meshes, "SashTailAMesh", monk_mat_map, sash_mat)
		_attach_monk_glb_part(_sash_tail_b, monk_meshes, "SashTailBMesh", monk_mat_map, sash_mat)
		_attach_monk_glb_part(_torso, monk_meshes, "TorsoMesh", monk_mat_map, robe_mat)
		_attach_monk_glb_part(_head, monk_meshes, "HeadMesh", monk_mat_map, skin_mat)
		_attach_monk_glb_part(_ponytail_upper, monk_meshes, "PonytailUpperMesh", monk_mat_map, brow_mat)
		_attach_monk_glb_part(_ponytail_lower, monk_meshes, "PonytailLowerMesh", monk_mat_map, brow_mat)
	else:
		# Flared Gouraud-shaded Shaolin kung-fu robe skirt / pelvis (multi-ring loft)
		_add_loft(_hips, "RobeSkirt", [
			{ "y": -0.27, "rx": 0.245, "rz": 0.305, "x_off": -0.004 },
			{ "y": -0.17, "rx": 0.215, "rz": 0.268, "x_off": -0.002 },
			{ "y": -0.06, "rx": 0.182, "rz": 0.232, "x_off": -0.006 },
			{ "y": 0.04, "rx": 0.156, "rz": 0.205, "x_off": -0.008 },
		], 8, robe_dark_mat, Vector3.ZERO)

		# Thick wrapped crimson sash belt + sculpted front knot accent
		_add_loft(_hips, "SashBelt", [
			{ "y": -0.01, "rx": 0.190, "rz": 0.238, "x_off": -0.006 },
			{ "y": 0.045, "rx": 0.206, "rz": 0.252, "x_off": -0.002 },
			{ "y": 0.105, "rx": 0.198, "rz": 0.242, "x_off": -0.004 },
			{ "y": 0.140, "rx": 0.168, "rz": 0.214, "x_off": -0.008 },
		], 8, sash_mat, Vector3.ZERO)
		_add_loft(_hips, "SashKnot", [
			{ "y": -0.04, "rx": 0.036, "rz": 0.044, "x_off": 0.0 },
			{ "y": 0.0, "rx": 0.056, "rz": 0.066, "x_off": 0.008 },
			{ "y": 0.04, "rx": 0.042, "rz": 0.050, "x_off": 0.002 },
		], 6, sash_mat, Vector3(0.205, 0.055, 0.0))

		_add_loft(_sash_front_flap, "FrontFlapMesh", [
			{ "y": -0.36, "rx": 0.014, "rz": 0.062, "x_off": 0.028 },
			{ "y": -0.22, "rx": 0.020, "rz": 0.078, "x_off": 0.016 },
			{ "y": -0.08, "rx": 0.022, "rz": 0.086, "x_off": 0.006 },
			{ "y": 0.01, "rx": 0.018, "rz": 0.068, "x_off": 0.0 },
		], 6, sash_mat, Vector3(0.01, 0.0, 0.0))

		_add_loft(_sash_tail_a, "SashTailAMesh", [
			{ "y": -0.38, "rx": 0.014, "rz": 0.036, "x_off": -0.042 },
			{ "y": -0.22, "rx": 0.018, "rz": 0.052, "x_off": -0.024 },
			{ "y": -0.07, "rx": 0.016, "rz": 0.060, "x_off": -0.008 },
			{ "y": 0.01, "rx": 0.014, "rz": 0.046, "x_off": 0.0 },
		], 6, sash_mat, Vector3(-0.01, 0.0, 0.0))

		_add_loft(_sash_tail_b, "SashTailBMesh", [
			{ "y": -0.32, "rx": 0.012, "rz": 0.032, "x_off": -0.036 },
			{ "y": -0.18, "rx": 0.016, "rz": 0.046, "x_off": -0.020 },
			{ "y": -0.06, "rx": 0.015, "rz": 0.052, "x_off": -0.006 },
			{ "y": 0.01, "rx": 0.012, "rz": 0.040, "x_off": 0.0 },
		], 6, sash_mat, Vector3(-0.01, 0.0, 0.0))

		# Single continuous human torso: hips -> narrow waist -> arched ribs -> broad pectorals -> shoulders -> sloping traps -> neck base
		_add_loft(_torso, "HumanTorso", [
			{ "y": -0.06, "rx": 0.155, "rz": 0.215, "x_off": -0.005 },
			{ "y": 0.04, "rx": 0.135, "rz": 0.185, "x_off": -0.012 },
			{ "y": 0.16, "rx": 0.155, "rz": 0.220, "x_off": -0.002 },
			{ "y": 0.28, "rx": 0.185, "rz": 0.275, "x_off": 0.016 },
			{ "y": 0.39, "rx": 0.205, "rz": 0.325, "x_off": 0.028 },
			{ "y": 0.49, "rx": 0.175, "rz": 0.295, "x_off": 0.012 },
			{ "y": 0.56, "rx": 0.125, "rz": 0.195, "x_off": 0.004 },
			{ "y": 0.60, "rx": 0.088, "rz": 0.105, "x_off": 0.0 },
		], 8, robe_mat, Vector3.ZERO)

		# Draped kung-fu vest/tunic trim panels & crossed Shaolin lapels hugging pectoral contour
		_add_loft(_torso, "InnerTunic", [
			{ "y": 0.27, "rx": 0.028, "rz": 0.072, "x_off": 0.010 },
			{ "y": 0.39, "rx": 0.036, "rz": 0.095, "x_off": 0.026 },
			{ "y": 0.50, "rx": 0.030, "rz": 0.082, "x_off": 0.010 },
		], 6, cream_mat, Vector3(0.202, 0.0, 0.0))
		var lapel_l := _add_box(_torso, "LapelL", Vector3(0.048, 0.34, 0.064), sash_mat, Vector3(0.222, 0.355, -0.078))
		lapel_l.rotation_degrees = Vector3(26.0, 0.0, 8.0)
		var lapel_r := _add_box(_torso, "LapelR", Vector3(0.048, 0.34, 0.064), sash_mat, Vector3(0.222, 0.355, 0.078))
		lapel_r.rotation_degrees = Vector3(-26.0, 0.0, 8.0)

		# Subtle draped shoulder vest hem accent
		_add_loft(_torso, "TunicTrim", [
			{ "y": 0.48, "rx": 0.172, "rz": 0.292, "x_off": 0.012 },
			{ "y": 0.535, "rx": 0.148, "rz": 0.242, "x_off": 0.006 },
			{ "y": 0.575, "rx": 0.112, "rz": 0.162, "x_off": 0.002 },
		], 8, robe_dark_mat, Vector3.ZERO)

		# Low-poly wooden prayer bead necklace (smooth Gouraud beads)
		var beads_root := Node3D.new()
		beads_root.name = "PrayerBeads"
		beads_root.position = Vector3(0.055, 0.46, 0.0)
		beads_root.rotation_degrees = Vector3(0.0, 0.0, -30.0)
		_torso.add_child(beads_root)
		var bead_count: int = 10
		for i in range(bead_count):
			var a: float = (float(i) / float(bead_count)) * TAU
			var bw: float = 0.078 if i == 0 else 0.054
			var b_pos := Vector3(cos(a) * 0.225, 0.0, sin(a) * 0.235)
			var bead := _add_smooth_prism(beads_root, "Bead_%d" % i, bw, bw, bw * 0.92, bw * 0.92, bw * 0.85, 6, bead_mat, b_pos)
			bead.rotation_degrees = Vector3(float(i) * 19.0, float(i) * 37.0, 0.0)

		# Continuous human head loft: neck base -> throat -> chin/jaw -> cheeks/mouth -> temples/eyes -> forehead -> crown
		_add_loft(_head, "HumanHead", [
			{ "y": -0.04, "rx": 0.084, "rz": 0.092, "x_off": -0.008 },
			{ "y": 0.03, "rx": 0.072, "rz": 0.074, "x_off": -0.004 },
			{ "y": 0.075, "rx": 0.098, "rz": 0.092, "x_off": 0.026 },
			{ "y": 0.135, "rx": 0.122, "rz": 0.114, "x_off": 0.022 },
			{ "y": 0.195, "rx": 0.138, "rz": 0.124, "x_off": 0.012 },
			{ "y": 0.265, "rx": 0.136, "rz": 0.122, "x_off": -0.002 },
			{ "y": 0.325, "rx": 0.104, "rz": 0.094, "x_off": -0.010 },
			{ "y": 0.358, "rx": 0.038, "rz": 0.034, "x_off": -0.012 },
		], 8, skin_mat, Vector3.ZERO)

		# Sculpted nose bridge wedge
		var nose := _add_loft(_head, "Nose", [
			{ "y": -0.032, "rx": 0.026, "rz": 0.022, "x_off": 0.008 },
			{ "y": 0.0, "rx": 0.020, "rz": 0.018, "x_off": 0.004 },
			{ "y": 0.034, "rx": 0.013, "rz": 0.015, "x_off": -0.004 },
		], 6, skin_mat, Vector3(0.146, 0.148, 0.0))
		nose.rotation_degrees = Vector3(0.0, 0.0, 12.0)

		# Subtle shaded eye sockets + focused martial-artist eyes & thin angled brows
		_add_smooth_prism(_head, "LeftSocket", 0.026, 0.052, 0.022, 0.048, 0.032, 6, socket_mat, Vector3(0.132, 0.178, -0.052))
		_add_smooth_prism(_head, "RightSocket", 0.026, 0.052, 0.022, 0.048, 0.032, 6, socket_mat, Vector3(0.132, 0.178, 0.052))
		_add_box(_head, "LeftEye", Vector3(0.018, 0.015, 0.030), eye_mat, Vector3(0.143, 0.176, -0.052))
		_add_box(_head, "RightEye", Vector3(0.018, 0.015, 0.030), eye_mat, Vector3(0.143, 0.176, 0.052))
		var lbrow := _add_box(_head, "LeftBrow", Vector3(0.022, 0.014, 0.054), brow_mat, Vector3(0.142, 0.204, -0.054))
		lbrow.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
		var rbrow := _add_box(_head, "RightBrow", Vector3(0.022, 0.014, 0.054), brow_mat, Vector3(0.142, 0.204, 0.054))
		rbrow.rotation_degrees = Vector3(12.0, 0.0, 0.0)

		# Compact sculpted ears
		_add_loft(_head, "LeftEar", [
			{ "y": -0.036, "rx": 0.022, "rz": 0.014, "x_off": -0.004 },
			{ "y": 0.0, "rx": 0.030, "rz": 0.018, "x_off": 0.0 },
			{ "y": 0.038, "rx": 0.024, "rz": 0.015, "x_off": 0.002 },
		], 6, skin_mat, Vector3(-0.004, 0.165, -0.126))
		_add_loft(_head, "RightEar", [
			{ "y": -0.036, "rx": 0.022, "rz": 0.014, "x_off": -0.004 },
			{ "y": 0.0, "rx": 0.030, "rz": 0.018, "x_off": 0.0 },
			{ "y": 0.038, "rx": 0.024, "rz": 0.015, "x_off": 0.002 },
		], 6, skin_mat, Vector3(-0.004, 0.165, 0.126))

		# Sleek cloth headband hugging oval cranium contour + tapered back tails
		_add_loft(_head, "BrowBand", [
			{ "y": 0.218, "rx": 0.144, "rz": 0.130, "x_off": 0.006 },
			{ "y": 0.244, "rx": 0.146, "rz": 0.132, "x_off": 0.002 },
			{ "y": 0.268, "rx": 0.142, "rz": 0.128, "x_off": -0.002 },
		], 8, sash_mat, Vector3.ZERO)
		var knot_a := _add_loft(_head, "BandTailA", [
			{ "y": -0.015, "rx": 0.026, "rz": 0.012, "x_off": -0.002 },
			{ "y": 0.0, "rx": 0.068, "rz": 0.018, "x_off": 0.0 },
			{ "y": 0.015, "rx": 0.022, "rz": 0.010, "x_off": 0.0 },
		], 6, sash_mat, Vector3(-0.195, 0.205, 0.036))
		knot_a.rotation_degrees = Vector3(0.0, 14.0, 26.0)
		var knot_b := _add_loft(_head, "BandTailB", [
			{ "y": -0.014, "rx": 0.022, "rz": 0.011, "x_off": -0.002 },
			{ "y": 0.0, "rx": 0.058, "rz": 0.016, "x_off": 0.0 },
			{ "y": 0.014, "rx": 0.020, "rz": 0.009, "x_off": 0.0 },
		], 6, sash_mat, Vector3(-0.185, 0.175, -0.036))
		knot_b.rotation_degrees = Vector3(0.0, -14.0, 40.0)

	# --- Left Arm ---
	_left_arm = Node3D.new()
	_left_arm.name = "LeftShoulder"
	_left_arm.position = Vector3(0.0, 0.45, -0.235)
	_torso.add_child(_left_arm)

	_left_elbow = Node3D.new()
	_left_elbow.name = "LeftElbow"
	_left_elbow.position = Vector3(0.0, -0.28, 0.0)
	_left_arm.add_child(_left_elbow)

	if use_monk_glb:
		_attach_monk_glb_part(_left_arm, monk_meshes, "LeftUpperArmMesh", monk_mat_map, robe_mat)
		_attach_monk_glb_part(_left_elbow, monk_meshes, "LeftForearmMesh", monk_mat_map, skin_mat)
	else:
		_add_loft(_left_arm, "LeftUpperArm", [
			{ "y": -0.285, "rx": 0.068, "rz": 0.062, "x_off": -0.002 },
			{ "y": -0.17, "rx": 0.088, "rz": 0.078, "x_off": 0.012 },
			{ "y": -0.08, "rx": 0.096, "rz": 0.086, "x_off": 0.006 },
			{ "y": 0.015, "rx": 0.102, "rz": 0.098, "x_off": 0.004 },
			{ "y": 0.065, "rx": 0.055, "rz": 0.055, "x_off": 0.0 },
		], 8, robe_mat, Vector3.ZERO)
		_add_loft(_left_elbow, "LeftForearm", [
			{ "y": -0.255, "rx": 0.048, "rz": 0.044, "x_off": 0.0 },
			{ "y": -0.20, "rx": 0.056, "rz": 0.050, "x_off": 0.002 },
			{ "y": -0.12, "rx": 0.068, "rz": 0.062, "x_off": 0.005 },
			{ "y": -0.045, "rx": 0.076, "rz": 0.070, "x_off": 0.008 },
			{ "y": 0.018, "rx": 0.064, "rz": 0.060, "x_off": -0.004 },
		], 8, skin_mat, Vector3.ZERO)
		_add_loft(_left_elbow, "LWristWrap", [
			{ "y": -0.252, "rx": 0.054, "rz": 0.050, "x_off": 0.0 },
			{ "y": -0.205, "rx": 0.062, "rz": 0.056, "x_off": 0.002 },
			{ "y": -0.155, "rx": 0.068, "rz": 0.062, "x_off": 0.004 },
		], 8, cream_mat, Vector3.ZERO)
		_add_loft(_left_elbow, "LeftFist", [
			{ "y": -0.345, "rx": 0.042, "rz": 0.036, "x_off": 0.006 },
			{ "y": -0.312, "rx": 0.058, "rz": 0.050, "x_off": 0.010 },
			{ "y": -0.278, "rx": 0.054, "rz": 0.048, "x_off": 0.004 },
			{ "y": -0.248, "rx": 0.044, "rz": 0.040, "x_off": 0.0 },
		], 8, skin_mat, Vector3(0.006, 0.0, 0.0))
		var l_thumb := _add_loft(_left_elbow, "LeftThumb", [
			{ "y": -0.024, "rx": 0.018, "rz": 0.016, "x_off": 0.004 },
			{ "y": 0.0, "rx": 0.022, "rz": 0.018, "x_off": 0.0 },
			{ "y": 0.024, "rx": 0.016, "rz": 0.014, "x_off": -0.002 },
		], 6, skin_mat, Vector3(0.046, -0.288, 0.030))
		l_thumb.rotation_degrees = Vector3(24.0, 0.0, -32.0)

	_left_hand_socket = Node3D.new()
	_left_hand_socket.name = "LeftHandSocket"
	_left_hand_socket.position = Vector3(0.008, -0.295, 0.0)
	_left_elbow.add_child(_left_hand_socket)

	# --- Right Arm ---
	_right_arm = Node3D.new()
	_right_arm.name = "RightShoulder"
	_right_arm.position = Vector3(0.0, 0.45, 0.235)
	_torso.add_child(_right_arm)

	_right_elbow = Node3D.new()
	_right_elbow.name = "RightElbow"
	_right_elbow.position = Vector3(0.0, -0.28, 0.0)
	_right_arm.add_child(_right_elbow)

	if use_monk_glb:
		_attach_monk_glb_part(_right_arm, monk_meshes, "RightUpperArmMesh", monk_mat_map, robe_mat)
		_attach_monk_glb_part(_right_elbow, monk_meshes, "RightForearmMesh", monk_mat_map, skin_mat)
	else:
		_add_loft(_right_arm, "RightUpperArm", [
			{ "y": -0.285, "rx": 0.068, "rz": 0.062, "x_off": -0.002 },
			{ "y": -0.17, "rx": 0.088, "rz": 0.078, "x_off": 0.012 },
			{ "y": -0.08, "rx": 0.096, "rz": 0.086, "x_off": 0.006 },
			{ "y": 0.015, "rx": 0.102, "rz": 0.098, "x_off": 0.004 },
			{ "y": 0.065, "rx": 0.055, "rz": 0.055, "x_off": 0.0 },
		], 8, robe_mat, Vector3.ZERO)
		_add_loft(_right_elbow, "RightForearm", [
			{ "y": -0.255, "rx": 0.048, "rz": 0.044, "x_off": 0.0 },
			{ "y": -0.20, "rx": 0.056, "rz": 0.050, "x_off": 0.002 },
			{ "y": -0.12, "rx": 0.068, "rz": 0.062, "x_off": 0.005 },
			{ "y": -0.045, "rx": 0.076, "rz": 0.070, "x_off": 0.008 },
			{ "y": 0.018, "rx": 0.064, "rz": 0.060, "x_off": -0.004 },
		], 8, skin_mat, Vector3.ZERO)
		_add_loft(_right_elbow, "RWristWrap", [
			{ "y": -0.252, "rx": 0.054, "rz": 0.050, "x_off": 0.0 },
			{ "y": -0.205, "rx": 0.062, "rz": 0.056, "x_off": 0.002 },
			{ "y": -0.155, "rx": 0.068, "rz": 0.062, "x_off": 0.004 },
		], 8, cream_mat, Vector3.ZERO)
		_add_loft(_right_elbow, "RightFist", [
			{ "y": -0.345, "rx": 0.042, "rz": 0.036, "x_off": 0.006 },
			{ "y": -0.312, "rx": 0.058, "rz": 0.050, "x_off": 0.010 },
			{ "y": -0.278, "rx": 0.054, "rz": 0.048, "x_off": 0.004 },
			{ "y": -0.248, "rx": 0.044, "rz": 0.040, "x_off": 0.0 },
		], 8, skin_mat, Vector3(0.006, 0.0, 0.0))
		var r_thumb := _add_loft(_right_elbow, "RightThumb", [
			{ "y": -0.024, "rx": 0.018, "rz": 0.016, "x_off": 0.004 },
			{ "y": 0.0, "rx": 0.022, "rz": 0.018, "x_off": 0.0 },
			{ "y": 0.024, "rx": 0.016, "rz": 0.014, "x_off": -0.002 },
		], 6, skin_mat, Vector3(0.046, -0.288, -0.030))
		r_thumb.rotation_degrees = Vector3(-24.0, 0.0, -32.0)

	_right_hand_socket = Node3D.new()
	_right_hand_socket.name = "RightHandSocket"
	_right_hand_socket.position = Vector3(0.008, -0.295, 0.0)
	_right_elbow.add_child(_right_hand_socket)

	# --- Left Leg ---
	_left_leg = Node3D.new()
	_left_leg.name = "LeftHip"
	_left_leg.position = Vector3(0.0, -0.04, -0.118)
	_hips.add_child(_left_leg)

	_left_knee = Node3D.new()
	_left_knee.name = "LeftKnee"
	_left_knee.position = Vector3(0.0, -0.40, 0.0)
	_left_leg.add_child(_left_knee)

	if use_monk_glb:
		_attach_monk_glb_part(_left_leg, monk_meshes, "LeftThighMesh", monk_mat_map, robe_mat)
		_attach_monk_glb_part(_left_knee, monk_meshes, "LeftShinMesh", monk_mat_map, cream_mat)
	else:
		_add_loft(_left_leg, "LeftThigh", [
			{ "y": -0.415, "rx": 0.095, "rz": 0.090, "x_off": 0.0 },
			{ "y": -0.33, "rx": 0.142, "rz": 0.132, "x_off": 0.004 },
			{ "y": -0.21, "rx": 0.168, "rz": 0.156, "x_off": 0.012 },
			{ "y": -0.08, "rx": 0.155, "rz": 0.145, "x_off": 0.010 },
			{ "y": 0.035, "rx": 0.132, "rz": 0.128, "x_off": 0.0 },
		], 8, robe_mat, Vector3.ZERO)
		_add_loft(_left_knee, "LeftShin", [
			{ "y": -0.365, "rx": 0.062, "rz": 0.058, "x_off": 0.0 },
			{ "y": -0.285, "rx": 0.072, "rz": 0.066, "x_off": -0.004 },
			{ "y": -0.185, "rx": 0.090, "rz": 0.082, "x_off": -0.012 },
			{ "y": -0.085, "rx": 0.102, "rz": 0.094, "x_off": -0.018 },
			{ "y": 0.025, "rx": 0.090, "rz": 0.086, "x_off": 0.008 },
		], 8, cream_mat, Vector3.ZERO)
		_add_loft(_left_knee, "LAnkleBand", [
			{ "y": -0.355, "rx": 0.068, "rz": 0.064, "x_off": 0.0 },
			{ "y": -0.322, "rx": 0.074, "rz": 0.068, "x_off": -0.002 },
			{ "y": -0.290, "rx": 0.078, "rz": 0.072, "x_off": -0.004 },
		], 8, sash_mat, Vector3.ZERO)
		_add_loft(_left_knee, "LeftFoot", [
			{ "y": -0.436, "rx": 0.138, "rz": 0.060, "x_off": 0.068 },
			{ "y": -0.422, "rx": 0.145, "rz": 0.066, "x_off": 0.074 },
			{ "y": -0.405, "rx": 0.132, "rz": 0.068, "x_off": 0.066 },
			{ "y": -0.382, "rx": 0.095, "rz": 0.062, "x_off": 0.032 },
			{ "y": -0.355, "rx": 0.068, "rz": 0.056, "x_off": 0.005 },
		], 8, shoe_mat, Vector3.ZERO)

	# --- Right Leg ---
	_right_leg = Node3D.new()
	_right_leg.name = "RightHip"
	_right_leg.position = Vector3(0.0, -0.04, 0.118)
	_hips.add_child(_right_leg)

	_right_knee = Node3D.new()
	_right_knee.name = "RightKnee"
	_right_knee.position = Vector3(0.0, -0.40, 0.0)
	_right_leg.add_child(_right_knee)

	if use_monk_glb:
		_attach_monk_glb_part(_right_leg, monk_meshes, "RightThighMesh", monk_mat_map, robe_mat)
		_attach_monk_glb_part(_right_knee, monk_meshes, "RightShinMesh", monk_mat_map, cream_mat)
	else:
		_add_loft(_right_leg, "RightThigh", [
			{ "y": -0.415, "rx": 0.095, "rz": 0.090, "x_off": 0.0 },
			{ "y": -0.33, "rx": 0.142, "rz": 0.132, "x_off": 0.004 },
			{ "y": -0.21, "rx": 0.168, "rz": 0.156, "x_off": 0.012 },
			{ "y": -0.08, "rx": 0.155, "rz": 0.145, "x_off": 0.010 },
			{ "y": 0.035, "rx": 0.132, "rz": 0.128, "x_off": 0.0 },
		], 8, robe_mat, Vector3.ZERO)
		_add_loft(_right_knee, "RightShin", [
			{ "y": -0.365, "rx": 0.062, "rz": 0.058, "x_off": 0.0 },
			{ "y": -0.285, "rx": 0.072, "rz": 0.066, "x_off": -0.004 },
			{ "y": -0.185, "rx": 0.090, "rz": 0.082, "x_off": -0.012 },
			{ "y": -0.085, "rx": 0.102, "rz": 0.094, "x_off": -0.018 },
			{ "y": 0.025, "rx": 0.090, "rz": 0.086, "x_off": 0.008 },
		], 8, cream_mat, Vector3.ZERO)
		_add_loft(_right_knee, "RAnkleBand", [
			{ "y": -0.355, "rx": 0.068, "rz": 0.064, "x_off": 0.0 },
			{ "y": -0.322, "rx": 0.074, "rz": 0.068, "x_off": -0.002 },
			{ "y": -0.290, "rx": 0.078, "rz": 0.072, "x_off": -0.004 },
		], 8, sash_mat, Vector3.ZERO)
		_add_loft(_right_knee, "RightFoot", [
			{ "y": -0.436, "rx": 0.138, "rz": 0.060, "x_off": 0.068 },
			{ "y": -0.422, "rx": 0.145, "rz": 0.066, "x_off": 0.074 },
			{ "y": -0.405, "rx": 0.132, "rz": 0.068, "x_off": 0.066 },
			{ "y": -0.382, "rx": 0.095, "rz": 0.062, "x_off": 0.032 },
			{ "y": -0.355, "rx": 0.068, "rz": 0.056, "x_off": 0.005 },
		], 8, shoe_mat, Vector3.ZERO)

	# Grounded contact shadow disc (tracks fighter X/Z at y = 0.015)
	_contact_shadow_mat = StandardMaterial3D.new()
	_contact_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_contact_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_contact_shadow_mat.albedo_color = Color(0.05, 0.03, 0.02, 0.42)
	_contact_shadow = MeshInstance3D.new()
	_contact_shadow.name = "ContactShadow"
	_contact_shadow.mesh = _make_faceted_prism(1.08, 1.08, 1.08, 1.08, 0.012, 8)
	_contact_shadow.material_override = _contact_shadow_mat
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact_shadow.top_level = true
	add_child(_contact_shadow)
	_contact_shadow.global_position = Vector3(global_position.x, 0.015, global_position.z)


# --- Procedural 3D Shaolin Weapon Loadouts ---

func _rebuild_weapons() -> void:
	if _right_weapon_node != null and is_instance_valid(_right_weapon_node):
		_right_weapon_node.queue_free()
		_right_weapon_node = null
	if _left_weapon_node != null and is_instance_valid(_left_weapon_node):
		_left_weapon_node.queue_free()
		_left_weapon_node = null

	match weapon_id:
		"staff":
			_right_weapon_node = _build_bo_staff()
			_right_hand_socket.add_child(_right_weapon_node)
		"saber":
			_right_weapon_node = _build_dao_saber(false)
			_right_hand_socket.add_child(_right_weapon_node)
			_left_weapon_node = _build_dao_saber(true)
			_left_hand_socket.add_child(_left_weapon_node)
		"guandao":
			_right_weapon_node = _build_guandao()
			_right_hand_socket.add_child(_right_weapon_node)
		_:
			# "fists" — unarmed monk
			pass


func _attach_monk_glb_part(parent: Node3D, meshes: Dictionary, mesh_name: String, mat_map: Dictionary, fallback_mat: Material) -> void:
	if not meshes.has(mesh_name):
		return
	var mesh: Mesh = meshes[mesh_name] as Mesh
	if mesh == null:
		return
	var mi := GLTFModelLoader.attach_mesh(parent, mesh, mesh_name, mat_map, fallback_mat)
	_body_meshes.append(mi)


func _build_bo_staff() -> Node3D:
	var root := Node3D.new()
	root.name = "BoStaff"
	# Extend along hand forward/up axis so punches/swings sweep naturally
	root.rotation_degrees = Vector3(0.0, 0.0, 82.0)

	var meshes: Dictionary = GLTFModelLoader.get_meshes("res://assets/models/weapon_bo_staff.glb")
	if not meshes.is_empty():
		var mat_map := {
			"Wood": PS1Materials.make_ps1_material(Color(0.46, 0.27, 0.13), "wood", Vector2(1.0, 4.0)),
			"Grip": PS1Materials.make_ps1_material(Color(0.70, 0.14, 0.14), "cloth", Vector2(1.5, 1.5)),
			"Gold": _make_metal_mat(Color(0.92, 0.74, 0.24), 0.30, 0.78),
		}
		var fallback := PS1Materials.make_ps1_material(Color(0.46, 0.27, 0.13), "wood", Vector2(1.0, 4.0))
		GLTFModelLoader.attach_all_meshes(root, "res://assets/models/weapon_bo_staff.glb", mat_map, fallback)
		return root

	var wood_mat := _make_mat(Color(0.46, 0.27, 0.13), 0.72)
	var gold_mat := _make_metal_mat(Color(0.92, 0.74, 0.24), 0.30, 0.78)
	var grip_mat := _make_mat(Color(0.70, 0.14, 0.14), 0.80)

	# 2.1m wooden shaft
	_add_w_cyl(root, "Shaft", 0.028, 0.028, 2.10, wood_mat, Vector3(0.0, 0.25, 0.0), 8)
	# Center grip wrap
	_add_w_cyl(root, "GripWrap", 0.032, 0.032, 0.26, grip_mat, Vector3.ZERO, 8)
	# Gold endcaps
	_add_w_cyl(root, "EndCapTop", 0.033, 0.031, 0.12, gold_mat, Vector3(0.0, 1.24, 0.0), 8)
	_add_w_cyl(root, "EndCapBot", 0.031, 0.033, 0.12, gold_mat, Vector3(0.0, -0.74, 0.0), 8)
	_add_w_cyl(root, "CollarTop", 0.035, 0.035, 0.035, gold_mat, Vector3(0.0, 0.14, 0.0), 8)
	_add_w_cyl(root, "CollarBot", 0.035, 0.035, 0.035, gold_mat, Vector3(0.0, -0.14, 0.0), 8)
	return root


func _build_dao_saber(is_left: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "DaoSaberL" if is_left else "DaoSaberR"
	root.rotation_degrees = Vector3(0.0, 0.0, 78.0)

	var meshes: Dictionary = GLTFModelLoader.get_meshes("res://assets/models/weapon_dao_saber.glb")
	if not meshes.is_empty():
		var mat_map := {
			"Wood": PS1Materials.make_ps1_material(Color(0.28, 0.14, 0.09), "wood", Vector2(1.0, 2.0)),
			"Gold": _make_metal_mat(Color(0.90, 0.70, 0.22), 0.34, 0.75),
			"Tassel": PS1Materials.make_ps1_material(Color(0.86, 0.10, 0.12), "cloth", Vector2(1.5, 1.5)),
			"Steel": _make_metal_mat(Color(0.84, 0.87, 0.92), 0.22, 0.88),
			"Edge": _make_metal_mat(Color(0.96, 0.98, 1.0), 0.14, 0.95),
		}
		var fallback := _make_metal_mat(Color(0.84, 0.87, 0.92), 0.22, 0.88)
		GLTFModelLoader.attach_all_meshes(root, "res://assets/models/weapon_dao_saber.glb", mat_map, fallback)
		return root

	var steel_mat := _make_metal_mat(Color(0.84, 0.87, 0.92), 0.22, 0.88)
	var edge_mat := _make_metal_mat(Color(0.96, 0.98, 1.0), 0.14, 0.95)
	var brass_mat := _make_metal_mat(Color(0.90, 0.70, 0.22), 0.34, 0.75)
	var hilt_mat := _make_mat(Color(0.28, 0.14, 0.09), 0.78)
	var tassel_mat := _make_mat(Color(0.86, 0.10, 0.12), 0.70)

	# Hilt & pommel
	_add_w_cyl(root, "Hilt", 0.024, 0.022, 0.22, hilt_mat, Vector3(0.0, -0.06, 0.0), 6)
	_add_w_box(root, "Pommel", Vector3(0.056, 0.042, 0.056), brass_mat, Vector3(0.0, -0.18, 0.0))
	# Crimson silk tassel
	var tassel := _add_w_box(root, "Tassel", Vector3(0.036, 0.22, 0.036), tassel_mat, Vector3(-0.04, -0.28, 0.0))
	tassel.rotation_degrees = Vector3(0.0, 0.0, 22.0)
	# Disc handguard
	_add_w_cyl(root, "Guard", 0.068, 0.068, 0.028, brass_mat, Vector3(0.0, 0.06, 0.0), 8)
	# Curved broadsword blade segments (widening toward tip)
	var b1 := _add_w_box(root, "BladeBase", Vector3(0.062, 0.34, 0.016), steel_mat, Vector3(0.01, 0.24, 0.0))
	b1.rotation_degrees = Vector3(0.0, 0.0, -4.0)
	var b2 := _add_w_box(root, "BladeMid", Vector3(0.088, 0.34, 0.015), steel_mat, Vector3(0.045, 0.54, 0.0))
	b2.rotation_degrees = Vector3(0.0, 0.0, -10.0)
	var b3 := _add_w_box(root, "BladeTip", Vector3(0.072, 0.22, 0.013), edge_mat, Vector3(0.095, 0.78, 0.0))
	b3.rotation_degrees = Vector3(0.0, 0.0, -24.0)
	return root


func _build_guandao() -> Node3D:
	var root := Node3D.new()
	root.name = "GuanDao"
	root.rotation_degrees = Vector3(0.0, 0.0, 82.0)

	var meshes: Dictionary = GLTFModelLoader.get_meshes("res://assets/models/weapon_guandao.glb")
	if not meshes.is_empty():
		var mat_map := {
			"Wood": PS1Materials.make_ps1_material(Color(0.24, 0.11, 0.08), "wood", Vector2(1.0, 4.0)),
			"Gold": _make_metal_mat(Color(0.95, 0.76, 0.22), 0.28, 0.82),
			"Steel": _make_metal_mat(Color(0.86, 0.90, 0.88), 0.20, 0.86),
			"Tassel": PS1Materials.make_ps1_material(Color(0.88, 0.12, 0.12), "cloth", Vector2(1.5, 1.5)),
			"Edge": _make_metal_mat(Color(0.95, 0.98, 0.96), 0.14, 0.94),
			"Jade": _make_metal_mat(Color(0.28, 0.80, 0.62), 0.24, 0.45),
		}
		var fallback := _make_metal_mat(Color(0.86, 0.90, 0.88), 0.20, 0.86)
		GLTFModelLoader.attach_all_meshes(root, "res://assets/models/weapon_guandao.glb", mat_map, fallback)
		return root

	var shaft_mat := _make_mat(Color(0.24, 0.11, 0.08), 0.55)
	var gold_mat := _make_metal_mat(Color(0.95, 0.76, 0.22), 0.28, 0.82)
	var jade_mat := _make_metal_mat(Color(0.28, 0.80, 0.62), 0.24, 0.45)
	var blade_mat := _make_metal_mat(Color(0.86, 0.90, 0.88), 0.20, 0.86)
	var tassel_mat := _make_mat(Color(0.88, 0.12, 0.12), 0.72)

	# Heavy lacquered polearm shaft
	_add_w_cyl(root, "Shaft", 0.032, 0.032, 1.95, shaft_mat, Vector3(0.0, 0.28, 0.0), 8)
	# Rear pommel spike
	_add_w_cyl(root, "PommelCollar", 0.038, 0.036, 0.10, gold_mat, Vector3(0.0, -0.68, 0.0), 8)
	_add_w_cyl(root, "PommelSpike", 0.004, 0.034, 0.18, blade_mat, Vector3(0.0, -0.82, 0.0), 6)
	# Bronze dragon collar
	_add_w_box(root, "DragonCollar", Vector3(0.11, 0.16, 0.085), gold_mat, Vector3(0.0, 1.24, 0.0))
	_add_w_box(root, "DragonCrest", Vector3(0.16, 0.07, 0.06), gold_mat, Vector3(-0.06, 1.26, 0.0))
	# Crimson tail tassel under dragon collar
	var tassel := _add_w_box(root, "DragonTassel", Vector3(0.048, 0.28, 0.048), tassel_mat, Vector3(-0.09, 1.08, 0.0))
	tassel.rotation_degrees = Vector3(0.0, 0.0, 18.0)
	# Heavy crescent jade-gold blade
	var g1 := _add_w_box(root, "BladeNeck", Vector3(0.13, 0.30, 0.024), jade_mat, Vector3(0.04, 1.44, 0.0))
	g1.rotation_degrees = Vector3(0.0, 0.0, -6.0)
	var g2 := _add_w_box(root, "BladeBelly", Vector3(0.22, 0.38, 0.020), blade_mat, Vector3(0.10, 1.72, 0.0))
	g2.rotation_degrees = Vector3(0.0, 0.0, -14.0)
	var g3 := _add_w_box(root, "BladeSpine", Vector3(0.055, 0.56, 0.028), gold_mat, Vector3(-0.03, 1.62, 0.0))
	g3.rotation_degrees = Vector3(0.0, 0.0, -8.0)
	var g4 := _add_w_box(root, "BladeTip", Vector3(0.14, 0.26, 0.016), jade_mat, Vector3(0.16, 1.98, 0.0))
	g4.rotation_degrees = Vector3(0.0, 0.0, -32.0)
	return root


# --- Procedural State Animations (17 Distinct Martial Arts States!) ---

func _process(delta: float) -> void:
	_anim_time += delta
	if _visual_root == null:
		return

	# Smooth full-3D facing rotation toward opponent
	var target_yaw: float = atan2(-_facing_dir.z, _facing_dir.x)
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, 1.0 - exp(-24.0 * delta))

	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	if _land_squash > 0.0:
		_land_squash = maxf(0.0, _land_squash - 10.0 * delta)

	# Default target pose (relaxed, natural Shaolin guard — elbows near ribcage)
	var hips_pos := Vector3(0.0, 0.80, 0.0)
	var hips_rot := Vector3.ZERO
	var torso_rot := Vector3.ZERO
	var head_rot := Vector3.ZERO
	var l_arm_rot := Vector3(-0.14, -0.06, 0.34)
	var l_elb_rot := Vector3(0.0, -0.14, 1.08)
	var r_arm_rot := Vector3(0.16, 0.08, 0.52)
	var r_elb_rot := Vector3(0.0, 0.16, 1.16)
	var l_leg_rot := Vector3(0.0, 0.0, -0.34)
	var l_knee_rot := Vector3(0.0, 0.0, -0.42)
	var r_leg_rot := Vector3(0.0, 0.0, 0.36)
	var r_knee_rot := Vector3(0.0, 0.0, -0.44)

	var show_charge: bool = false
	var blend: float = 16.0
	var snap_hips_rot: bool = false

	match _state:
		State.IDLE:
			# Grounded, athletic martial-arts stance with breathing weave & elbow phase lag
			var bounce: float = sin(_anim_time * 4.2)
			var weave: float = sin(_anim_time * 2.1)
			var elb_lag: float = sin(_anim_time * 4.2 - 0.65)
			hips_pos.y = 0.81 + bounce * 0.025
			hips_pos.z = weave * 0.025
			torso_rot = Vector3(weave * 0.035, -0.22 + weave * 0.10, -0.06 + bounce * 0.03)
			head_rot = Vector3(0.0, 0.20 - weave * 0.07, 0.05 - bounce * 0.02)
			l_arm_rot = Vector3(-0.18 + weave * 0.12, -0.10 + weave * 0.14, 0.42 + bounce * 0.16)
			l_elb_rot = Vector3(0.0, -0.18 - elb_lag * 0.12, 1.02 - elb_lag * 0.20)
			r_arm_rot = Vector3(0.20 - weave * 0.12, 0.12 - weave * 0.14, 0.58 - bounce * 0.16)
			r_elb_rot = Vector3(0.0, 0.20 + elb_lag * 0.12, 1.12 + elb_lag * 0.20)
			l_leg_rot = Vector3(0.08, 0.0, -0.22)
			l_knee_rot = Vector3(0.0, 0.0, -0.14)
			r_leg_rot = Vector3(-0.08, 0.0, 0.28)
			r_knee_rot = Vector3(0.0, 0.0, -0.34)

		State.INTRO:
			# Classic Shaolin salute: fist-into-open-palm bow
			var p: float = clampf(_state_time / INTRO_DURATION, 0.0, 1.0)
			var salute: float = sin(p * PI)
			hips_pos.y = 0.82 - salute * 0.08
			torso_rot = Vector3(0.0, 0.0, -0.34 * salute)
			head_rot = Vector3(0.0, 0.0, -0.16 * salute)
			l_arm_rot = Vector3(lerpf(-0.14, -0.26, salute), lerpf(-0.06, -0.38, salute), lerpf(0.34, 1.06, salute))
			l_elb_rot = Vector3(0.0, lerpf(-0.14, -0.46, salute), lerpf(1.08, 1.38, salute))
			r_arm_rot = Vector3(lerpf(0.16, 0.28, salute), lerpf(0.08, 0.38, salute), lerpf(0.52, 1.12, salute))
			r_elb_rot = Vector3(0.0, lerpf(0.16, 0.46, salute), lerpf(1.16, 1.38, salute))
			l_leg_rot = Vector3(0.0, 0.0, -0.18 - 0.14 * salute)
			l_knee_rot = Vector3(0.0, 0.0, -0.22 - 0.22 * salute)
			r_leg_rot = Vector3(0.0, 0.0, 0.20 + 0.14 * salute)
			r_knee_rot = Vector3(0.0, 0.0, -0.24 - 0.22 * salute)
			blend = 14.0

		State.VICTORY:
			# Dramatic deep horse stance + raised weapon/fist salute!
			var p: float = minf(1.0, _state_time / 0.45)
			var pulse: float = sin(_anim_time * 4.2) * 0.04
			var elb_pulse: float = sin(_anim_time * 4.2 - 0.5) * 0.05
			hips_pos.y = lerpf(0.82, 0.68 + pulse, p)
			torso_rot = Vector3(0.0, 0.18 * p, 0.08 * p)
			head_rot = Vector3(0.0, -0.14 * p, -0.06 * p)
			l_arm_rot = Vector3(-0.24 * p, -0.12 * p, -0.22 * p + pulse * 0.5)
			l_elb_rot = Vector3(0.0, -0.18 * p, 1.28 + elb_pulse)
			r_arm_rot = Vector3(0.20 * p, 0.08 * p, 2.68 * p + pulse)
			r_elb_rot = Vector3(0.0, 0.08 * p, 0.30 - elb_pulse * 0.6)
			l_leg_rot = Vector3(0.28 * p, 0.0, -0.44 * p)
			l_knee_rot = Vector3(0.0, 0.0, -0.68 * p)
			r_leg_rot = Vector3(-0.28 * p, 0.0, 0.44 * p)
			r_knee_rot = Vector3(0.0, 0.0, -0.68 * p)
			show_charge = true
			blend = 12.0

		State.WALK:
			# Continuous 2D Locomotion Blending: smooth 360° anatomical gait cycle
			_walk_cycle += delta * clampf(horiz_spd * 2.15, 4.5, 16.5)
			var stride_amp: float = clampf(horiz_spd / MOVE_SPEED, 0.35, 1.25)
			var right_dir := _facing_dir.cross(Vector3.UP).normalized()
			var fwd_spd: float = velocity.dot(_facing_dir)
			var lat_spd: float = velocity.dot(right_dir)
			var move_spd: float = maxf(0.01, Vector2(fwd_spd, lat_spd).length())
			var fwd_ratio: float = clampf(fwd_spd / move_spd, -1.0, 1.0)
			var lat_ratio: float = clampf(lat_spd / move_spd, -1.0, 1.0)
			var fwd_blend: float = maxf(0.0, fwd_ratio)
			var s: float = sin(_walk_cycle)
			var c: float = cos(_walk_cycle)
			var s_lag: float = sin(_walk_cycle - 0.48)

			# Hip yaw, shoulder counter-twist, pelvic bounce & lateral weight shift
			var run_lean: float = maxf(0.0, stride_amp - 0.95) * 0.22 * fwd_ratio
			hips_pos.y = 0.79 + absf(s) * 0.048 * stride_amp
			hips_pos.z = -s * 0.03 * stride_amp
			hips_rot = Vector3(
				lat_ratio * 0.08 * stride_amp,
				s * 0.14 * stride_amp - lat_ratio * 0.14,
				0.0
			)
			torso_rot = Vector3(
				-lat_ratio * 0.06 * stride_amp + s * 0.03 * stride_amp,
				-0.10 - s * 0.22 * stride_amp + lat_ratio * 0.14,
				-0.12 * fwd_ratio - run_lean
			)
			head_rot = Vector3(
				0.0,
				0.10 - s * 0.10 * stride_amp,
				0.08 * fwd_ratio + run_lean * 0.45
			)

			# Heel-strike & mid-swing knee-lift blended seamlessly across fwd_ratio / lat_ratio
			var l_lift: float = maxf(0.0, c)
			var r_lift: float = maxf(0.0, -c)
			var stance_bias: float = 0.18 * (1.0 - absf(fwd_ratio) * 0.65)
			l_leg_rot = Vector3(
				s * 0.42 * stride_amp * lat_ratio,
				0.0,
				s * 0.56 * stride_amp * fwd_ratio - stance_bias
			)
			r_leg_rot = Vector3(
				-s * 0.42 * stride_amp * lat_ratio,
				0.0,
				-s * 0.56 * stride_amp * fwd_ratio + stance_bias
			)
			l_knee_rot = Vector3(0.0, 0.0, -(0.14 + l_lift * 0.62 * stride_amp + maxf(0.0, -s * fwd_ratio) * 0.26 * stride_amp))
			r_knee_rot = Vector3(0.0, 0.0, -(0.14 + r_lift * 0.62 * stride_amp + maxf(0.0, s * fwd_ratio) * 0.26 * stride_amp))

			# Continuous blend between counter-phase athletic arm swing & nimble guard bounce
			var l_swing: float = -s * stride_amp
			var r_swing: float = s * stride_amp
			var l_arm_run := Vector3(-0.14 + l_swing * 0.08, -0.06 + l_swing * 0.14, 0.16 + l_swing * 0.72)
			var l_elb_run := Vector3(0.0, -0.12 - l_swing * 0.10, lerpf(0.30, 1.18, clampf(0.5 - s_lag * 0.5, 0.0, 1.0)))
			var r_arm_run := Vector3(0.16 - r_swing * 0.08, 0.06 - r_swing * 0.14, 0.20 + r_swing * 0.72)
			var r_elb_run := Vector3(0.0, 0.14 + r_swing * 0.10, lerpf(0.30, 1.18, clampf(0.5 + s_lag * 0.5, 0.0, 1.0)))

			var l_arm_grd := Vector3(-0.18 - s * 0.10 * stride_amp, -0.10 + s_lag * 0.12 * stride_amp, 0.44 + s * 0.26 * stride_amp)
			var l_elb_grd := Vector3(0.0, -0.16 - s_lag * 0.12 * stride_amp, 1.06 + s_lag * 0.26 * stride_amp)
			var r_arm_grd := Vector3(0.20 + s * 0.10 * stride_amp, 0.12 - s_lag * 0.12 * stride_amp, 0.58 - s * 0.26 * stride_amp)
			var r_elb_grd := Vector3(0.0, 0.18 + s_lag * 0.12 * stride_amp, 1.14 - s_lag * 0.26 * stride_amp)

			l_arm_rot = l_arm_grd.lerp(l_arm_run, fwd_blend)
			l_elb_rot = l_elb_grd.lerp(l_elb_run, fwd_blend)
			r_arm_rot = r_arm_grd.lerp(r_arm_run, fwd_blend)
			r_elb_rot = r_elb_grd.lerp(r_elb_run, fwd_blend)

		State.DASH:
			# True 360° Tucked Somersault Dodge Roll!
			var p: float = clampf(_state_time / DASH_DURATION, 0.0, 1.0)
			var forward_dot: float = _dash_vec.dot(_facing_dir)
			var right_dir := _facing_dir.cross(Vector3.UP).normalized()
			var side_dot: float = _dash_vec.dot(right_dir)
			var roll_arc: float = sin(p * PI)
			hips_pos.y = 0.56 + roll_arc * 0.22
			if absf(side_dot) > absf(forward_dot) * 1.1:
				var s_sign: float = 1.0 if side_dot >= 0.0 else -1.0
				hips_rot = Vector3(-s_sign * p * TAU, 0.0, 0.0)
			else:
				var f_sign: float = 1.0 if forward_dot >= 0.0 else -1.0
				hips_rot = Vector3(0.0, 0.0, -f_sign * p * TAU)
			torso_rot = Vector3(0.0, 0.0, -0.58)
			head_rot = Vector3(0.0, 0.0, -0.35)
			l_arm_rot = Vector3(-0.22, -0.18, 0.88)
			l_elb_rot = Vector3(0.0, -0.22, 1.52)
			r_arm_rot = Vector3(0.22, 0.18, 0.88)
			r_elb_rot = Vector3(0.0, 0.22, 1.52)
			l_leg_rot = Vector3(0.0, 0.0, 1.25)
			l_knee_rot = Vector3(0.0, 0.0, -1.78)
			r_leg_rot = Vector3(0.0, 0.0, 1.25)
			r_knee_rot = Vector3(0.0, 0.0, -1.78)
			snap_hips_rot = true
			blend = 30.0

		State.JUMP:
			hips_pos.y = 0.94
			torso_rot = Vector3(0.0, 0.0, -0.20)
			l_arm_rot = Vector3(-0.20, -0.08, 0.96)
			l_elb_rot = Vector3(0.0, -0.12, 1.04)
			r_arm_rot = Vector3(0.22, 0.08, -0.46)
			r_elb_rot = Vector3(0.0, 0.12, 0.92)
			l_leg_rot = Vector3(0.0, 0.0, 1.25)
			l_knee_rot = Vector3(0.0, 0.0, -0.22)
			r_leg_rot = Vector3(0.0, 0.0, 0.58)
			r_knee_rot = Vector3(0.0, 0.0, -1.68)

		State.AIR_KICK: # Flying Shaolin Kick
			hips_pos.y = 0.98
			hips_rot = Vector3(0.0, 0.0, 0.36)
			torso_rot = Vector3(0.0, 0.16, 0.24)
			head_rot = Vector3(0.0, -0.14, -0.22)
			r_leg_rot = Vector3(0.0, 0.0, 1.36)
			r_knee_rot = Vector3(0.0, 0.0, -0.05)
			l_leg_rot = Vector3(0.0, 0.0, 0.32)
			l_knee_rot = Vector3(0.0, 0.0, -1.78)
			l_arm_rot = Vector3(-0.32, -0.10, -0.72)
			l_elb_rot = Vector3(0.0, -0.10, 0.78)
			r_arm_rot = Vector3(0.26, 0.12, 0.98)
			r_elb_rot = Vector3(0.0, 0.14, 0.96)
			if _air_kick_heavy:
				show_charge = true
			blend = 28.0

		State.BLOCK:
			# Grounded tight forearm-guard shielding face & ribs (elbows tucked naturally)
			hips_pos.y = 0.74
			torso_rot = Vector3(0.0, 0.0, 0.14)
			head_rot = Vector3(0.0, 0.0, -0.10)
			l_arm_rot = Vector3(-0.22, -0.24, 1.06)
			l_elb_rot = Vector3(0.0, -0.44, 1.48)
			r_arm_rot = Vector3(0.22, 0.24, 1.12)
			r_elb_rot = Vector3(0.0, 0.44, 1.48)
			l_leg_rot = Vector3(0.0, 0.0, -0.40)
			l_knee_rot = Vector3(0.0, 0.0, -0.48)
			r_leg_rot = Vector3(0.0, 0.0, 0.42)
			r_knee_rot = Vector3(0.0, 0.0, -0.50)

		State.LIGHT_1: # Explosive Lead Snap Jab (windup → full whip extension, crisp hikite chamber)
			var p: float = clampf(_state_time / 0.27, 0.0, 1.0)
			if p < 0.22:
				var w: float = p / 0.22
				hips_pos.y = 0.77
				torso_rot = Vector3(0.0, -0.34 * w, 0.10 * w)
				r_arm_rot = Vector3(0.18, 0.14, lerpf(0.58, -0.55, w))
				r_elb_rot = Vector3(0.0, 0.18, lerpf(1.12, 1.58, w))
				l_arm_rot = Vector3(-0.18, -0.10, lerpf(0.42, 0.68, w))
				l_elb_rot = Vector3(0.0, -0.18, lerpf(1.02, 1.18, w))
			else:
				var ext: float = sin(clampf((p - 0.22) / 0.78, 0.0, 1.0) * PI)
				var elb_snap: float = sin(clampf((p - 0.28) / 0.70, 0.0, 1.0) * PI)
				hips_pos.y = 0.78
				torso_rot = Vector3(0.0, 0.58 * ext, -0.22 * ext)
				r_arm_rot = Vector3(0.10 * (1.0 - ext), 0.10 * (1.0 - ext), lerpf(0.58, 1.75, ext))
				r_elb_rot = Vector3(0.0, lerpf(0.16, 0.0, elb_snap), lerpf(1.12, 0.04, elb_snap))
				# Crisp hikite chamber: off-hand snaps hard back to hip
				l_arm_rot = Vector3(-0.20, -0.14, lerpf(0.42, -0.58, ext))
				l_elb_rot = Vector3(0.0, -0.18, lerpf(1.02, 1.62, ext))
			blend = 30.0

		State.LIGHT_2: # Explosive Cross Punch (big coil → full whip extension, crisp hikite chamber)
			var p: float = clampf(_state_time / 0.31, 0.0, 1.0)
			if p < 0.24:
				var w: float = p / 0.24
				hips_pos.y = 0.76
				torso_rot = Vector3(0.0, 0.42 * w, 0.12 * w)
				l_arm_rot = Vector3(-0.18, -0.14, lerpf(0.42, -0.62, w))
				l_elb_rot = Vector3(0.0, -0.18, lerpf(1.02, 1.60, w))
				r_arm_rot = Vector3(0.18, 0.10, lerpf(0.58, 0.76, w))
				r_elb_rot = Vector3(0.0, 0.18, lerpf(1.12, 1.18, w))
			else:
				var ext: float = sin(clampf((p - 0.24) / 0.76, 0.0, 1.0) * PI)
				var elb_snap: float = sin(clampf((p - 0.30) / 0.68, 0.0, 1.0) * PI)
				hips_pos.y = 0.76
				torso_rot = Vector3(0.0, -0.68 * ext, -0.26 * ext)
				l_arm_rot = Vector3(-0.10 * (1.0 - ext), -0.10 * (1.0 - ext), lerpf(0.42, 1.75, ext))
				l_elb_rot = Vector3(0.0, lerpf(-0.14, 0.0, elb_snap), lerpf(1.02, 0.04, elb_snap))
				# Crisp hikite chamber on right arm
				r_arm_rot = Vector3(0.20, 0.14, lerpf(0.58, -0.58, ext))
				r_elb_rot = Vector3(0.0, 0.18, lerpf(1.12, 1.62, ext))
			blend = 30.0

		State.LIGHT_3: # High Spinning Roundhouse Kick (organic counter-balance arms)
			var p: float = clampf(_state_time / 0.44, 0.0, 1.0)
			var ext: float = sin(p * PI)
			hips_pos.y = 0.92 + ext * 0.16
			hips_rot = Vector3(0.0, p * TAU, 0.34 * ext)
			torso_rot = Vector3(0.0, 0.0, 0.22 * ext)
			r_leg_rot = Vector3(0.0, 0.0, lerpf(0.32, 1.78, ext))
			r_knee_rot = Vector3(0.0, 0.0, lerpf(-0.34, -0.04, ext))
			l_leg_rot = Vector3(0.0, 0.0, -0.36 * ext)
			l_knee_rot = Vector3(0.0, 0.0, -0.52 * ext)
			l_arm_rot = Vector3(-0.34, -0.12, lerpf(0.34, 0.62, ext))
			l_elb_rot = Vector3(0.0, -0.16, lerpf(1.08, 1.24, ext))
			r_arm_rot = Vector3(0.32, 0.12, lerpf(0.52, -0.38, ext))
			r_elb_rot = Vector3(0.0, 0.14, lerpf(1.16, 0.88, ext))
			snap_hips_rot = true
			blend = 26.0

		State.LOW_SWEEP: # Spinning Low Leg Sweep (relaxed balance arms)
			var p: float = clampf(_state_time / 0.48, 0.0, 1.0)
			var ext: float = sin(p * PI)
			hips_pos.y = lerpf(0.76, 0.38, ext)
			hips_rot = Vector3(0.0, -p * TAU, 0.16 * ext)
			torso_rot = Vector3(0.0, 0.0, -0.34 * ext)
			head_rot = Vector3(0.0, 0.0, 0.20 * ext)
			r_leg_rot = Vector3(0.0, 0.0, lerpf(0.32, 1.48, ext))
			r_knee_rot = Vector3(0.0, 0.0, lerpf(-0.38, -0.04, ext))
			l_leg_rot = Vector3(0.0, 0.0, -0.45 * ext)
			l_knee_rot = Vector3(0.0, 0.0, -1.68 * ext)
			l_arm_rot = Vector3(-0.32, -0.08, 0.14)
			l_elb_rot = Vector3(0.0, -0.10, 0.62)
			r_arm_rot = Vector3(0.28, 0.14, 0.68)
			r_elb_rot = Vector3(0.0, 0.16, 1.08)
			snap_hips_rot = true
			blend = 28.0

		State.UPPERCUT: # Rising Shaolin Dragon Uppercut (deep coil → explosive whip drive → recover)
			var p: float = clampf(_state_time / 0.52, 0.0, 1.0)
			show_charge = true
			if p < 0.28:
				var w: float = p / 0.28
				hips_pos.y = lerpf(0.78, 0.54, w)
				torso_rot = Vector3(0.0, -0.62 * w, -0.34 * w)
				r_arm_rot = Vector3(0.24, 0.14, lerpf(0.58, -0.82, w))
				r_elb_rot = Vector3(0.0, 0.14, lerpf(1.12, 1.62, w))
				l_arm_rot = Vector3(-0.22, -0.14, lerpf(0.42, 0.72, w))
				l_elb_rot = Vector3(0.0, -0.20, lerpf(1.02, 1.38, w))
				l_leg_rot = Vector3(0.0, 0.0, -0.58 * w)
				l_knee_rot = Vector3(0.0, 0.0, -0.92 * w)
				r_leg_rot = Vector3(0.0, 0.0, 0.48 * w)
				r_knee_rot = Vector3(0.0, 0.0, -0.88 * w)
			else:
				var t: float = clampf((p - 0.28) / 0.22, 0.0, 1.0)
				var elb_t: float = clampf((p - 0.32) / 0.22, 0.0, 1.0)
				var recover: float = 1.0 - clampf((p - 0.62) / 0.38, 0.0, 1.0)
				var drive: float = t * recover
				var elb_drive: float = elb_t * recover
				hips_pos.y = 0.88 + 0.16 * drive
				torso_rot = Vector3(0.0, 0.68 * drive, 0.22 * drive)
				r_arm_rot = Vector3(0.12 * (1.0 - recover), 0.08 * (1.0 - recover), lerpf(-0.82, 2.84, t) * recover + 0.58 * (1.0 - recover))
				r_elb_rot = Vector3(0.0, 0.10 * (1.0 - recover), lerpf(1.62, 0.06, elb_drive))
				# Crisp hikite chamber on non-striking left arm
				l_arm_rot = Vector3(-0.20, -0.14, lerpf(0.72, -0.58, drive))
				l_elb_rot = Vector3(0.0, -0.18, lerpf(1.38, 1.62, drive))
				r_leg_rot = Vector3(0.0, 0.0, 1.15 * drive)
				r_knee_rot = Vector3(0.0, 0.0, -1.62 * drive)
				l_leg_rot = Vector3(0.0, 0.0, -0.18)
				l_knee_rot = Vector3(0.0, 0.0, -0.12)
			blend = 28.0

		State.HEAVY:
			# Weapon-Specific Heavy Animations with whip-like shoulder→elbow chain!
			var p: float = clampf(_state_time / 0.56, 0.0, 1.0)
			show_charge = true
			match weapon_id:
				"staff":
					# Overhead Bo Staff Slam
					if p < 0.38:
						var w: float = p / 0.38
						hips_pos.y = lerpf(0.78, 0.88, w)
						torso_rot = Vector3(0.0, 0.0, 0.36 * w)
						r_arm_rot = Vector3(0.18, 0.08, lerpf(0.54, 2.90, w))
						r_elb_rot = Vector3(0.0, 0.10, lerpf(1.14, 0.68, w))
						l_arm_rot = Vector3(-0.18, -0.08, lerpf(0.36, 2.60, w))
						l_elb_rot = Vector3(0.0, -0.10, lerpf(1.08, 0.82, w))
					else:
						var t: float = clampf((p - 0.38) / 0.22, 0.0, 1.0)
						var elb_t: float = clampf((p - 0.42) / 0.22, 0.0, 1.0)
						var rec: float = 1.0 - clampf((p - 0.68) / 0.32, 0.0, 1.0)
						var slam: float = t * rec
						var elb_slam: float = elb_t * rec
						hips_pos.y = 0.72
						torso_rot = Vector3(0.0, 0.0, -0.44 * slam)
						r_arm_rot = Vector3(0.10 * (1.0 - rec), 0.06 * (1.0 - rec), lerpf(2.90, 0.92, t) * rec + 0.54 * (1.0 - rec))
						r_elb_rot = Vector3(0.0, 0.08 * (1.0 - rec), lerpf(0.68, 0.14, elb_slam))
						l_arm_rot = Vector3(-0.10 * (1.0 - rec), -0.06 * (1.0 - rec), lerpf(2.60, 0.98, t) * rec + 0.36 * (1.0 - rec))
						l_elb_rot = Vector3(0.0, -0.08 * (1.0 - rec), lerpf(0.82, 0.28, elb_slam))
				"saber":
					# Twin Dao Crossed X-Slash
					if p < 0.34:
						var w: float = p / 0.34
						hips_pos.y = 0.74
						torso_rot = Vector3(0.0, 0.28 * w, 0.24 * w)
						l_arm_rot = Vector3(-0.72 * w, -0.42 * w, lerpf(0.36, 1.92, w))
						l_elb_rot = Vector3(0.0, -0.18 * w, lerpf(1.08, 0.76, w))
						r_arm_rot = Vector3(0.72 * w, 0.42 * w, lerpf(0.52, 1.92, w))
						r_elb_rot = Vector3(0.0, 0.18 * w, lerpf(1.16, 0.76, w))
					else:
						var t: float = clampf((p - 0.34) / 0.22, 0.0, 1.0)
						var elb_t: float = clampf((p - 0.38) / 0.22, 0.0, 1.0)
						var rec: float = 1.0 - clampf((p - 0.66) / 0.34, 0.0, 1.0)
						var slash: float = t * rec
						var elb_slash: float = elb_t * rec
						hips_pos.y = 0.76
						torso_rot = Vector3(0.0, 0.0, -0.32 * slash)
						l_arm_rot = Vector3(lerpf(-0.72, 0.62, t) * rec, 0.46 * slash, lerpf(1.92, 1.08, t) * rec + 0.36 * (1.0 - rec))
						l_elb_rot = Vector3(0.0, -0.12 * (1.0 - rec), lerpf(0.76, 0.20, elb_slash))
						r_arm_rot = Vector3(lerpf(0.72, -0.62, t) * rec, -0.46 * slash, lerpf(1.92, 1.08, t) * rec + 0.52 * (1.0 - rec))
						r_elb_rot = Vector3(0.0, 0.12 * (1.0 - rec), lerpf(0.76, 0.20, elb_slash))
				"guandao":
					# Wide Guan Dao Dragon Cleave (220° sweeping arc!)
					if p < 0.38:
						var w: float = p / 0.38
						hips_pos.y = 0.74
						torso_rot = Vector3(0.0, -1.15 * w, 0.18 * w)
						r_arm_rot = Vector3(0.42 * w, -0.72 * w, lerpf(0.54, 1.38, w))
						r_elb_rot = Vector3(0.0, 0.12, lerpf(1.16, 0.48, w))
						l_arm_rot = Vector3(-0.32 * w, -0.42 * w, lerpf(0.36, 1.18, w))
						l_elb_rot = Vector3(0.0, -0.12, lerpf(1.08, 0.72, w))
					else:
						var t: float = clampf((p - 0.38) / 0.24, 0.0, 1.0)
						var elb_t: float = clampf((p - 0.42) / 0.24, 0.0, 1.0)
						var rec: float = 1.0 - clampf((p - 0.70) / 0.30, 0.0, 1.0)
						var cleave: float = t * rec
						var elb_cleave: float = elb_t * rec
						hips_pos.y = 0.72
						torso_rot = Vector3(0.0, lerpf(-1.15, 1.45, t) * rec, -0.24 * cleave)
						r_arm_rot = Vector3(0.10 * (1.0 - rec), lerpf(-0.72, 1.12, t) * rec, lerpf(1.38, 1.54, t) * rec + 0.54 * (1.0 - rec))
						r_elb_rot = Vector3(0.0, 0.10 * (1.0 - rec), lerpf(0.48, 0.10, elb_cleave))
						l_arm_rot = Vector3(-0.10 * (1.0 - rec), lerpf(-0.42, 0.82, t) * rec, lerpf(1.18, 1.18, t) * rec + 0.36 * (1.0 - rec))
						l_elb_rot = Vector3(0.0, -0.10 * (1.0 - rec), lerpf(0.72, 0.42, elb_cleave))
				_:
					# Iron Fist Double Chi Palm Thrust (deep hip coil → explosive whip extension!)
					if p < 0.35:
						var w: float = p / 0.35
						hips_pos.y = 0.72
						torso_rot = Vector3(0.0, -0.22 * w, 0.34 * w)
						l_arm_rot = Vector3(-0.22, -0.14, lerpf(0.42, -0.82, w))
						l_elb_rot = Vector3(0.0, -0.18, lerpf(1.02, 1.62, w))
						r_arm_rot = Vector3(0.22, 0.14, lerpf(0.58, -0.82, w))
						r_elb_rot = Vector3(0.0, 0.18, lerpf(1.12, 1.62, w))
					else:
						var t: float = clampf((p - 0.35) / 0.25, 0.0, 1.0)
						var elb_t: float = clampf((p - 0.40) / 0.25, 0.0, 1.0)
						var recover: float = 1.0 - clampf((p - 0.65) / 0.35, 0.0, 1.0)
						var thrust: float = t * recover
						var elb_thrust: float = elb_t * recover
						hips_pos.y = 0.78
						torso_rot = Vector3(0.0, 0.22 * thrust, -0.38 * thrust)
						l_arm_rot = Vector3(-0.14, -0.06, lerpf(-0.82, 1.75, t) * recover + 0.42 * (1.0 - recover))
						l_elb_rot = Vector3(0.0, -0.10 * (1.0 - recover), lerpf(1.62, 0.04, elb_thrust))
						r_arm_rot = Vector3(0.14, 0.06, lerpf(-0.82, 1.75, t) * recover + 0.58 * (1.0 - recover))
						r_elb_rot = Vector3(0.0, 0.10 * (1.0 - recover), lerpf(1.62, 0.04, elb_thrust))
			blend = 26.0

		State.SPECIAL: # Dragon/Tiger Chi Wave (deep hip coil → explosive whip extension → recoil)
			var p: float = clampf(_state_time / 0.54, 0.0, 1.0)
			show_charge = true
			if p < 0.40:
				var w: float = p / 0.40
				hips_pos.y = 0.74
				torso_rot = Vector3(0.0, -0.68 * w, 0.28 * w)
				l_arm_rot = Vector3(-0.18, -0.16, lerpf(0.42, -0.90, w))
				l_elb_rot = Vector3(0.0, -0.22, lerpf(1.02, 1.62, w))
				r_arm_rot = Vector3(0.18, 0.16, lerpf(0.58, -0.90, w))
				r_elb_rot = Vector3(0.0, 0.22, lerpf(1.12, 1.62, w))
			else:
				var r: float = clampf((p - 0.40) / 0.20, 0.0, 1.0)
				var elb_r: float = clampf((p - 0.45) / 0.20, 0.0, 1.0)
				var recoil: float = clampf((p - 0.72) / 0.28, 0.0, 1.0)
				hips_pos.y = 0.80
				torso_rot = Vector3(0.0, 0.48 * (1.0 - recoil), -0.34 * (1.0 - (p - 0.40) * 0.8))
				l_arm_rot = Vector3(-0.12, -0.06, lerpf(-0.90, 1.75, r) - recoil * 0.24)
				l_elb_rot = Vector3(0.0, -0.08 * recoil, lerpf(1.62, 0.04, elb_r) + recoil * 0.34)
				r_arm_rot = Vector3(0.12, 0.06, lerpf(-0.90, 1.75, r) - recoil * 0.24)
				r_elb_rot = Vector3(0.0, 0.08 * recoil, lerpf(1.62, 0.04, elb_r) + recoil * 0.34)
			blend = 24.0

		State.HITSTUN:
			var stagger: float = sin(_state_time * 24.0) * 0.06
			hips_pos.y = 0.78
			hips_rot = Vector3(0.0, 0.0, 0.28)
			torso_rot = Vector3(0.0, 0.0, 0.36)
			head_rot = Vector3(0.0, 0.0, 0.32)
			l_arm_rot = Vector3(-0.28, -0.10, -0.16 + stagger)
			l_elb_rot = Vector3(0.0, -0.08, 0.48 - stagger * 0.5)
			r_arm_rot = Vector3(0.30, 0.10, -0.22 - stagger)
			r_elb_rot = Vector3(0.0, 0.08, 0.52 + stagger * 0.5)
			blend = 24.0

		State.KO:
			var f: float = clampf(_state_time / 0.55, 0.0, 1.0)
			hips_pos.y = lerpf(0.84, 0.20, f)
			hips_rot = Vector3(0.0, 0.0, lerpf(0.25, 1.54, f))
			torso_rot = Vector3(0.0, 0.0, 0.14)
			head_rot = Vector3(0.0, 0.0, 0.20)
			# Arms flop and rest relaxed beside the body on the ground
			l_arm_rot = Vector3(lerpf(-0.24, -0.62, f), -0.10 * f, lerpf(-0.18, -0.32, f))
			l_elb_rot = Vector3(0.0, -0.06 * f, lerpf(0.55, 0.18, f))
			r_arm_rot = Vector3(lerpf(0.24, 0.58, f), 0.10 * f, lerpf(0.22, 0.28, f))
			r_elb_rot = Vector3(0.0, 0.06 * f, lerpf(0.55, 0.22, f))
			l_leg_rot = Vector3(0.0, 0.0, -0.15)
			r_leg_rot = Vector3(0.0, 0.0, 0.12)
			blend = 12.0

	# Soft landing squash (weighty touchdown compression on hips & knees)
	if _land_squash > 0.0 and _state != State.KO and _state != State.DASH:
		hips_pos.y -= 0.08 * _land_squash
		l_knee_rot.z -= 0.22 * _land_squash
		r_knee_rot.z -= 0.22 * _land_squash

	# Smooth body lean into movement direction (adds weighty Tekken/Sifu fluidity)
	var right_axis: Vector3 = _facing_dir.cross(Vector3.UP).normalized()
	var vel_fwd: float = velocity.dot(_facing_dir)
	var vel_lat: float = velocity.dot(right_axis)
	var lean_target := Vector2.ZERO
	if not snap_hips_rot and _state != State.KO:
		lean_target = Vector2(
			clampf(vel_lat / MOVE_SPEED, -1.0, 1.0) * 0.09,
			clampf(-vel_fwd / MOVE_SPEED, -1.0, 1.0) * 0.11
		)
	_move_lean = _move_lean.lerp(lean_target, 1.0 - exp(-12.0 * delta))
	if not snap_hips_rot and _state != State.KO:
		hips_rot.x += _move_lean.x
		hips_rot.z += _move_lean.y

	var w: float = 1.0 - exp(-blend * delta)
	var w_elb: float = 1.0 - exp(-(blend * 0.75) * delta)
	_hips.position = _hips.position.lerp(hips_pos, w)
	if snap_hips_rot:
		_hips.rotation = hips_rot
	else:
		_slerp_rot(_hips, hips_rot, w)
	_slerp_rot(_torso, torso_rot, w)
	_slerp_rot(_head, head_rot, w)
	_slerp_rot(_left_arm, l_arm_rot, w)
	_slerp_rot(_left_elbow, l_elb_rot, w_elb)
	_slerp_rot(_right_arm, r_arm_rot, w)
	_slerp_rot(_right_elbow, r_elb_rot, w_elb)
	_slerp_rot(_left_leg, l_leg_rot, w)
	_slerp_rot(_left_knee, l_knee_rot, w)
	_slerp_rot(_right_leg, r_leg_rot, w)
	_slerp_rot(_right_knee, r_knee_rot, w)

	# 2-segment damped spring-physics ponytail
	var delta_yaw: float = wrapf(_visual_root.rotation.y - _prev_visual_yaw, -PI, PI)
	_prev_visual_yaw = _visual_root.rotation.y
	if _ponytail_upper != null and _ponytail_lower != null:
		var dt: float = minf(delta, 0.05)
		var yaw_rate: float = delta_yaw / maxf(0.001, delta)
		var idle_sway_z: float = sin(_anim_time * 3.1) * 0.035
		var idle_sway_y: float = cos(_anim_time * 2.4) * 0.03
		# x = pitch around Z (negative lifts tail up/back), y = yaw whip around Y
		var target_a := Vector2(
			clampf(idle_sway_z - clampf(vel_fwd / MOVE_SPEED, -1.0, 1.8) * 0.24 + clampf(velocity.y / JUMP_VELOCITY, -1.2, 1.2) * 0.22, -0.78, 0.52),
			clampf(idle_sway_y + clampf(yaw_rate * 0.085, -0.75, 0.75) - clampf(vel_lat / MOVE_SPEED, -1.5, 1.5) * 0.24, -0.85, 0.85)
		)
		var acc_a: Vector2 = (target_a - _pony_rot_a) * 78.0 - _pony_vel_a * 10.5
		_pony_vel_a += acc_a * dt
		_pony_rot_a += _pony_vel_a * dt
		_pony_rot_a.x = clampf(_pony_rot_a.x, -0.85, 0.60)
		_pony_rot_a.y = clampf(_pony_rot_a.y, -0.95, 0.95)

		var target_b := Vector2(
			clampf(target_a.x * 1.15 - _pony_vel_a.x * 0.055 + sin(_anim_time * 4.2 - 0.55) * 0.04, -0.85, 0.62),
			clampf(target_a.y * 1.20 - _pony_vel_a.y * 0.055 + cos(_anim_time * 3.3 - 0.45) * 0.035, -0.95, 0.95)
		)
		var acc_b: Vector2 = (target_b - _pony_rot_b) * 52.0 - _pony_vel_b * 7.8
		_pony_vel_b += acc_b * dt
		_pony_rot_b += _pony_vel_b * dt
		_pony_rot_b.x = clampf(_pony_rot_b.x, -0.90, 0.65)
		_pony_rot_b.y = clampf(_pony_rot_b.y, -0.95, 0.95)

		_ponytail_upper.rotation = Vector3(0.0, _pony_rot_a.y, _pony_rot_a.x)
		_ponytail_lower.rotation = Vector3(0.0, _pony_rot_b.y - _pony_rot_a.y * 0.45, _pony_rot_b.x - _pony_rot_a.x * 0.40)

	# Swaying angular sash tails & front flap based on 3D horizontal movement speed
	var speed_sway: float = clampf(horiz_spd * 0.11, 0.0, 0.72)
	_sash_tail_a.rotation.z = -0.15 - speed_sway + sin(_anim_time * 7.5) * 0.12
	_sash_tail_b.rotation.z = -0.12 - speed_sway * 0.85 + cos(_anim_time * 6.8) * 0.12
	if _sash_front_flap != null:
		_sash_front_flap.rotation.z = 0.08 + speed_sway * 0.55 + sin(_anim_time * 5.2) * 0.08

	# Stylized cartoon chi aura VFX (only toggle on state change)
	if show_charge != _chi_aura_active:
		_chi_aura_active = show_charge
		COMBAT_VFX.set_chi_aura(self, show_charge, chi_color)

	# Grounded contact shadow disc (tracks fighter X/Z)
	if _contact_shadow != null and _contact_shadow_mat != null:
		var height: float = maxf(0.0, global_position.y)
		var height_t: float = clampf(height / 2.6, 0.0, 1.0)
		var s_base: float = lerpf(1.0, 0.50, height_t)
		var ko_stretch: float = 1.65 if _state == State.KO else 1.0
		_contact_shadow.global_position = Vector3(global_position.x, 0.015, global_position.z)
		_contact_shadow.scale = Vector3(s_base * ko_stretch, 1.0, s_base * 0.85)
		_contact_shadow_mat.albedo_color.a = lerpf(0.42, 0.16, height_t)


# --- Visual Helpers ---

func _slerp_rot(node: Node3D, target_euler: Vector3, weight: float) -> void:
	var target_q := Quaternion.from_euler(target_euler)
	node.quaternion = node.quaternion.slerp(target_q, weight)


func _set_hit_flash(enabled: bool) -> void:
	for mesh in _body_meshes:
		if is_instance_valid(mesh):
			mesh.material_override = _hit_flash_mat if enabled else null


func _spawn_hit_sparks(pos: Vector3, spark_color: Color, heavy: bool, blocked: bool = false) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	if blocked:
		COMBAT_VFX.spawn_block_sparks(host, pos, -_facing_dir, false)
	else:
		COMBAT_VFX.spawn_hit_spark(host, pos, heavy, float(facing), spark_color)


func _spawn_dust_puff(pos: Vector3, dir: Vector3, intensity: float = 1.0) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	COMBAT_VFX.spawn_dust_puff(host, pos, dir, 6 if intensity >= 1.1 else 4, intensity)


func _make_lofted_mesh(rings: Array, sides: int = 8) -> ArrayMesh:
	var segs: int = maxi(3, sides)
	var ring_count: int = rings.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if ring_count < 2:
		return st.commit()

	# Precompute vertex positions & angles for every ring so Gouraud normals blend smoothly
	var verts: Array = []
	var cos_a: PackedFloat32Array = PackedFloat32Array()
	var sin_a: PackedFloat32Array = PackedFloat32Array()
	cos_a.resize(segs)
	sin_a.resize(segs)
	for i in range(segs):
		var a: float = (float(i) / float(segs)) * TAU
		cos_a[i] = cos(a)
		sin_a[i] = sin(a)

	var y_min: float = float(rings[0].get("y", 0.0))
	var y_max: float = float(rings[ring_count - 1].get("y", 0.0))
	var y_span: float = maxf(0.001, absf(y_max - y_min))

	for r in range(ring_count):
		var cfg: Dictionary = rings[r]
		var ry: float = float(cfg.get("y", 0.0))
		var rx: float = maxf(0.001, float(cfg.get("rx", 0.1)))
		var rz: float = maxf(0.001, float(cfg.get("rz", rx)))
		var x_off: float = float(cfg.get("x_off", 0.0))
		var z_off: float = float(cfg.get("z_off", 0.0))
		var row: PackedVector3Array = PackedVector3Array()
		row.resize(segs)
		for i in range(segs):
			row[i] = Vector3(x_off + cos_a[i] * rx, ry, z_off + sin_a[i] * rz)
		verts.append(row)

	# Compute smooth central-difference Gouraud normals across all lofted side rings
	var norms: Array = []
	for r in range(ring_count):
		var r_prev: int = maxi(0, r - 1)
		var r_next: int = mini(ring_count - 1, r + 1)
		var row_n: PackedVector3Array = PackedVector3Array()
		row_n.resize(segs)
		var row_cur: PackedVector3Array = verts[r]
		var row_prev: PackedVector3Array = verts[r_prev]
		var row_next: PackedVector3Array = verts[r_next]
		for i in range(segs):
			var i_prev: int = (i - 1 + segs) % segs
			var i_next: int = (i + 1) % segs
			var tang_u: Vector3 = row_cur[i_next] - row_cur[i_prev]
			var tang_v: Vector3 = row_next[i] - row_prev[i]
			var n: Vector3 = tang_v.cross(tang_u)
			if n.length_squared() < 0.0000001:
				n = Vector3(cos_a[i], 0.0, sin_a[i])
			row_n[i] = n.normalized()
		norms.append(row_n)

	# Side quads between consecutive rings (smooth group 0, CW front-face winding for Godot 4)
	st.set_smooth_group(0)
	for r in range(ring_count - 1):
		var row0: PackedVector3Array = verts[r]
		var row1: PackedVector3Array = verts[r + 1]
		var n_row0: PackedVector3Array = norms[r]
		var n_row1: PackedVector3Array = norms[r + 1]
		var v0: float = 1.0 - clampf((float(rings[r].get("y", 0.0)) - y_min) / y_span, 0.0, 1.0)
		var v1: float = 1.0 - clampf((float(rings[r + 1].get("y", 0.0)) - y_min) / y_span, 0.0, 1.0)
		for i in range(segs):
			var i_next: int = (i + 1) % segs
			var u0: float = float(i) / float(segs)
			var u1: float = float(i + 1) / float(segs)

			var b0: Vector3 = row0[i]
			var b1: Vector3 = row0[i_next]
			var t0: Vector3 = row1[i]
			var t1: Vector3 = row1[i_next]

			var nb0: Vector3 = n_row0[i]
			var nb1: Vector3 = n_row0[i_next]
			var nt0: Vector3 = n_row1[i]
			var nt1: Vector3 = n_row1[i_next]

			st.set_normal(nb0)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(b0)
			st.set_normal(nt0)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(t0)
			st.set_normal(nt1)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(t1)

			st.set_normal(nb0)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(b0)
			st.set_normal(nt1)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(t1)
			st.set_normal(nb1)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(b1)

	# Clean closed flat top and bottom caps (smooth group -1, CW winding)
	var bot_cfg: Dictionary = rings[0]
	var top_cfg: Dictionary = rings[ring_count - 1]
	var bot_c := Vector3(float(bot_cfg.get("x_off", 0.0)), float(bot_cfg.get("y", 0.0)), float(bot_cfg.get("z_off", 0.0)))
	var top_c := Vector3(float(top_cfg.get("x_off", 0.0)), float(top_cfg.get("y", 0.0)), float(top_cfg.get("z_off", 0.0)))
	var bot_row: PackedVector3Array = verts[0]
	var top_row: PackedVector3Array = verts[ring_count - 1]

	st.set_smooth_group(-1)
	for i in range(segs):
		var i_next: int = (i + 1) % segs
		var c0: float = cos_a[i]
		var s0: float = sin_a[i]
		var c1: float = cos_a[i_next]
		var s1: float = sin_a[i_next]

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(top_c)
		st.set_uv(Vector2(0.5 + c0 * 0.5, 0.5 + s0 * 0.5))
		st.add_vertex(top_row[i])
		st.set_uv(Vector2(0.5 + c1 * 0.5, 0.5 + s1 * 0.5))
		st.add_vertex(top_row[i_next])

		st.set_normal(Vector3.DOWN)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(bot_c)
		st.set_uv(Vector2(0.5 + c1 * 0.5, 0.5 + s1 * 0.5))
		st.add_vertex(bot_row[i_next])
		st.set_uv(Vector2(0.5 + c0 * 0.5, 0.5 + s0 * 0.5))
		st.add_vertex(bot_row[i])

	return st.commit()


func _add_loft(
	parent: Node3D,
	node_name: String,
	rings: Array,
	sides: int,
	mat: Material,
	pos: Vector3
) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = _make_lofted_mesh(rings, sides)
	m.set_surface_override_material(0, mat)
	m.position = pos
	parent.add_child(m)
	_body_meshes.append(m)
	return m


func _make_faceted_prism(bw: float, bd: float, tw: float, td: float, h: float, sides: int = 6, smooth_sides: bool = false) -> ArrayMesh:
	var segs: int = maxi(3, sides)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var y_bot: float = -h * 0.5
	var y_top: float = h * 0.5
	var brx: float = bw * 0.5
	var brz: float = bd * 0.5
	var trx: float = tw * 0.5
	var trz: float = td * 0.5
	var avg_rx: float = maxf(0.005, (brx + trx) * 0.5)
	var avg_rz: float = maxf(0.005, (brz + trz) * 0.5)
	var slope_x: float = (brx - trx) / maxf(0.005, h)
	var slope_z: float = (brz - trz) / maxf(0.005, h)
	var bot_c := Vector3(0.0, y_bot, 0.0)
	var top_c := Vector3(0.0, y_top, 0.0)

	for i in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var b0 := Vector3(c0 * brx, y_bot, s0 * brz)
		var b1 := Vector3(c1 * brx, y_bot, s1 * brz)
		var t0 := Vector3(c0 * trx, y_top, s0 * trz)
		var t1 := Vector3(c1 * trx, y_top, s1 * trz)

		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)

		# Side quad (CW when viewed from outside in Godot 4)
		if smooth_sides:
			st.set_smooth_group(0)
			var n0 := Vector3(c0 / avg_rx, (slope_x * absf(c0) + slope_z * absf(s0)), s0 / avg_rz).normalized()
			var n1 := Vector3(c1 / avg_rx, (slope_x * absf(c1) + slope_z * absf(s1)), s1 / avg_rz).normalized()
			st.set_normal(n0)
			st.set_uv(Vector2(u0, 1.0))
			st.add_vertex(b0)
			st.set_normal(n0)
			st.set_uv(Vector2(u0, 0.0))
			st.add_vertex(t0)
			st.set_normal(n1)
			st.set_uv(Vector2(u1, 0.0))
			st.add_vertex(t1)

			st.set_normal(n0)
			st.set_uv(Vector2(u0, 1.0))
			st.add_vertex(b0)
			st.set_normal(n1)
			st.set_uv(Vector2(u1, 0.0))
			st.add_vertex(t1)
			st.set_normal(n1)
			st.set_uv(Vector2(u1, 1.0))
			st.add_vertex(b1)
		else:
			st.set_smooth_group(-1)
			var side_n: Vector3 = (t0 - b0).cross(t1 - b0).normalized()
			st.set_normal(side_n)
			st.set_uv(Vector2(u0, 1.0))
			st.add_vertex(b0)
			st.set_uv(Vector2(u0, 0.0))
			st.add_vertex(t0)
			st.set_uv(Vector2(u1, 0.0))
			st.add_vertex(t1)

			st.set_uv(Vector2(u0, 1.0))
			st.add_vertex(b0)
			st.set_uv(Vector2(u1, 0.0))
			st.add_vertex(t1)
			st.set_uv(Vector2(u1, 1.0))
			st.add_vertex(b1)

		# Flat caps
		st.set_smooth_group(-1)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(top_c)
		st.set_uv(Vector2(0.5 + c0 * 0.5, 0.5 + s0 * 0.5))
		st.add_vertex(t0)
		st.set_uv(Vector2(0.5 + c1 * 0.5, 0.5 + s1 * 0.5))
		st.add_vertex(t1)

		st.set_normal(Vector3.DOWN)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(bot_c)
		st.set_uv(Vector2(0.5 + c1 * 0.5, 0.5 + s1 * 0.5))
		st.add_vertex(b1)
		st.set_uv(Vector2(0.5 + c0 * 0.5, 0.5 + s0 * 0.5))
		st.add_vertex(b0)

	return st.commit()


func _make_mat(color: Color, roughness: float) -> StandardMaterial3D:
	if _ps1_mat_script != null and _ps1_mat_script.has_method("make_flat_material"):
		var custom_mat: Variant = _ps1_mat_script.call("make_flat_material", color, roughness)
		if custom_mat is StandardMaterial3D:
			return custom_mat as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _make_metal_mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _add_w_cyl(parent: Node3D, node_name: String, top_r: float, bot_r: float, h: float, mat: Material, pos: Vector3, segs: int = 6) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = _make_faceted_prism(bot_r * 2.0, bot_r * 2.0, top_r * 2.0, top_r * 2.0, h, mini(segs, 6))
	m.set_surface_override_material(0, mat)
	m.position = pos
	parent.add_child(m)
	return m


func _add_w_box(parent: Node3D, node_name: String, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.set_surface_override_material(0, mat)
	m.position = pos
	parent.add_child(m)
	return m


func _add_smooth_prism(
	parent: Node3D,
	node_name: String,
	bw: float,
	bd: float,
	tw: float,
	td: float,
	h: float,
	sides: int,
	mat: Material,
	pos: Vector3
) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = _make_faceted_prism(bw, bd, tw, td, h, sides, true)
	m.set_surface_override_material(0, mat)
	m.position = pos
	parent.add_child(m)
	_body_meshes.append(m)
	return m


func _add_prism(
	parent: Node3D,
	node_name: String,
	bw: float,
	bd: float,
	tw: float,
	td: float,
	h: float,
	sides: int,
	mat: Material,
	pos: Vector3
) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = _make_faceted_prism(bw, bd, tw, td, h, sides)
	m.set_surface_override_material(0, mat)
	m.position = pos
	parent.add_child(m)
	_body_meshes.append(m)
	return m


func _add_prism_fx(
	parent: Node3D,
	node_name: String,
	bw: float,
	bd: float,
	tw: float,
	td: float,
	h: float,
	sides: int,
	mat: Material,
	pos: Vector3
) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = _make_faceted_prism(bw, bd, tw, td, h, sides)
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


func _add_box(parent: Node3D, node_name: String, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.set_surface_override_material(0, mat)
	m.position = pos
	parent.add_child(m)
	_body_meshes.append(m)
	return m
