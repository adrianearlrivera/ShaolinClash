class_name ShaolinFighter
extends CharacterBody3D

# --- Exports (contract) ---
@export var player_id: int = 1
@export var fighter_name: String = "Master Liang"
@export var robe_color: Color = Color(0.95, 0.55, 0.1)
@export var sash_color: Color = Color(0.75, 0.12, 0.12)
@export var chi_color: Color = Color(1.0, 0.78, 0.2)
@export var is_ai: bool = false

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

const GRAVITY: float = 28.0
const MOVE_SPEED: float = 5.4
const DASH_SPEED: float = 12.2
const DASH_DURATION: float = 0.18
const DASH_COOLDOWN: float = 0.36
const DOUBLE_TAP_WINDOW: float = 0.24
const JUMP_VELOCITY: float = 10.6
const STAGE_MIN_X: float = -7.5
const STAGE_MAX_X: float = 7.5
const SPECIAL_CHI_COST: float = 40.0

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
	SPECIAL,
	HITSTUN,
	KO,
}

# --- Combat State ---
var _state: State = State.IDLE
var _state_time: float = 0.0
var _anim_time: float = 0.0
var _hitstun_duration: float = 0.0
var _attack_has_hit: bool = false
var _projectile_spawned: bool = false
var _queued_light: bool = false
var _queued_heavy: bool = false
var _air_kick_heavy: bool = false
var _hit_flash_timer: float = 0.0
var _shield_flash_timer: float = 0.0
var _ko_settled: bool = false
var _knockdown_dir: float = -1.0
var _dash_dir: int = 1
var _dash_cooldown: float = 0.0
var _dash_dust_spawned: bool = false
var _tap_left_timer: float = 0.0
var _tap_right_timer: float = 0.0
var _was_on_floor: bool = true

# --- AI Input Buffer ---
var _ai_move_dir: float = 0.0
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
var _left_chi_aura: MeshInstance3D = null
var _right_arm: Node3D = null
var _right_elbow: Node3D = null
var _right_chi_aura: MeshInstance3D = null
var _left_leg: Node3D = null
var _left_knee: Node3D = null
var _right_leg: Node3D = null
var _right_knee: Node3D = null
var _sash_tail_a: Node3D = null
var _sash_tail_b: Node3D = null
var _block_shield: MeshInstance3D = null
var _block_shield_mat: StandardMaterial3D = null
var _chi_charge_aura: MeshInstance3D = null
var _chi_charge_mat: StandardMaterial3D = null
var _left_aura_mat: StandardMaterial3D = null
var _right_aura_mat: StandardMaterial3D = null
var _contact_shadow: MeshInstance3D = null
var _contact_shadow_mat: StandardMaterial3D = null

var _body_meshes: Array[MeshInstance3D] = []
var _hit_flash_mat: StandardMaterial3D = null


func _ready() -> void:
	facing = 1 if player_id == 1 else -1
	_build_visual_rig()
	_visual_root.rotation.y = 0.0 if facing >= 0 else PI
	global_position.z = 0.0
	health_changed.emit(player_id, health, max_health)
	chi_changed.emit(player_id, chi, max_chi)


# --- Public API (contract) ---

func reset_for_round(spawn_pos: Vector3, face_dir: int) -> void:
	global_position = Vector3(clampf(spawn_pos.x, STAGE_MIN_X, STAGE_MAX_X), spawn_pos.y, 0.0)
	velocity = Vector3.ZERO
	facing = 1 if face_dir >= 0 else -1
	health = max_health
	chi = 25.0
	combo_count = 0
	can_act = false
	_state = State.IDLE
	_state_time = 0.0
	_hitstun_duration = 0.0
	_attack_has_hit = false
	_projectile_spawned = false
	_queued_light = false
	_queued_heavy = false
	_air_kick_heavy = false
	_hit_flash_timer = 0.0
	_shield_flash_timer = 0.0
	_ko_settled = false
	_dash_dir = facing
	_dash_cooldown = 0.0
	_dash_dust_spawned = false
	_tap_left_timer = 0.0
	_tap_right_timer = 0.0
	_was_on_floor = true
	_clear_ai_triggers()
	_set_hit_flash(false)

	if _visual_root != null:
		_visual_root.rotation = Vector3(0.0, 0.0 if facing >= 0 else PI, 0.0)
		_visual_root.position = Vector3.ZERO
	if _block_shield != null:
		_block_shield.visible = false
	if _chi_charge_aura != null:
		_chi_charge_aura.visible = false
	if _contact_shadow != null:
		_contact_shadow.global_position = Vector3(global_position.x, 0.015, 0.0)
		_contact_shadow.scale = Vector3.ONE

	health_changed.emit(player_id, health, max_health)
	chi_changed.emit(player_id, chi, max_chi)


func set_ai_input(move_dir: float, jump: bool, block: bool, light: bool, heavy: bool, special: bool) -> void:
	_ai_move_dir = clampf(move_dir, -1.0, 1.0)
	_ai_block = block
	if jump:
		_ai_jump = true
	if light:
		_ai_light = true
	if heavy:
		_ai_heavy = true
	if special:
		_ai_special = true


func apply_hit(damage: float, knockback: Vector3, hitstun: float, is_heavy: bool, attacker: ShaolinFighter, hit_pos: Vector3) -> void:
	if _state == State.KO:
		return

	var blocked: bool = is_blocking()
	var actual_damage: float = damage * 0.25 if blocked else damage
	var spawn_pos: Vector3 = hit_pos
	spawn_pos.z = 0.0

	health = maxf(0.0, health - actual_damage)
	health_changed.emit(player_id, health, max_health)

	if blocked:
		_shield_flash_timer = 0.2
		_add_chi(10.0 if is_heavy else 6.0)
		velocity.x = knockback.x * 0.35
		velocity.y = maxf(velocity.y, 0.0)
		_state_time = 0.0
		_hitstun_duration = maxf(0.08, hitstun * 0.42)
		_spawn_hit_sparks(spawn_pos, chi_color.lightened(0.25), false)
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
	_attack_has_hit = true
	_spawn_hit_sparks(spawn_pos, Color(1.0, 0.85, 0.25) if is_heavy else Color(1.0, 0.96, 0.72), is_heavy)

	if health <= 0.0:
		_state = State.KO
		_state_time = 0.0
		_knockdown_dir = signf(knockback.x) if absf(knockback.x) > 0.05 else float(-facing)
		velocity = Vector3(_knockdown_dir * maxf(4.8, absf(knockback.x)), maxf(4.6, knockback.y), 0.0)
		if attacker != null:
			attacker.combo_count = atk_combo
		hit_landed.emit(attacker_id, player_id, actual_damage, false, is_heavy, spawn_pos, atk_combo)
		ko_occurred.emit(player_id)
		return

	_state = State.HITSTUN
	_state_time = 0.0
	_hitstun_duration = maxf(0.14, hitstun)
	velocity.x = knockback.x
	if knockback.y > 0.5:
		velocity.y = knockback.y
	hit_landed.emit(attacker_id, player_id, actual_damage, false, is_heavy, spawn_pos, atk_combo)


func is_attacking() -> bool:
	return _state in [State.LIGHT_1, State.LIGHT_2, State.LIGHT_3, State.AIR_KICK, State.HEAVY, State.SPECIAL]


func is_blocking() -> bool:
	return _state == State.BLOCK


func is_stunned() -> bool:
	return _state == State.HITSTUN


func is_ko() -> bool:
	return _state == State.KO


# --- Physics & Combat Loop ---

func _physics_process(delta: float) -> void:
	_state_time += delta

	# Timers for flash effects & dash double-tap windows
	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_flash_timer <= 0.0:
			_set_hit_flash(false)
	if _shield_flash_timer > 0.0:
		_shield_flash_timer -= delta
	if _dash_cooldown > 0.0:
		_dash_cooldown -= delta
	if _tap_left_timer > 0.0:
		_tap_left_timer -= delta
	if _tap_right_timer > 0.0:
		_tap_right_timer -= delta

	# Read input
	var move_dir: float = 0.0
	var jump_pressed: bool = false
	var block_held: bool = false
	var light_pressed: bool = false
	var heavy_pressed: bool = false
	var special_pressed: bool = false
	var dash_request: int = 0

	if can_act and _state != State.KO:
		if is_ai:
			move_dir = _ai_move_dir
			jump_pressed = _ai_jump
			block_held = _ai_block
			light_pressed = _ai_light
			heavy_pressed = _ai_heavy
			special_pressed = _ai_special
		else:
			var prefix: String = "p1_" if player_id == 1 else "p2_"
			if _action_pressed(prefix + "left"):
				move_dir -= 1.0
			if _action_pressed(prefix + "right"):
				move_dir += 1.0
			if _action_just_pressed(prefix + "left"):
				if _tap_left_timer > 0.0 and _dash_cooldown <= 0.0:
					dash_request = -1
					_tap_left_timer = 0.0
				else:
					_tap_left_timer = DOUBLE_TAP_WINDOW
					_tap_right_timer = 0.0
			if _action_just_pressed(prefix + "right"):
				if _tap_right_timer > 0.0 and _dash_cooldown <= 0.0:
					dash_request = 1
					_tap_right_timer = 0.0
				else:
					_tap_right_timer = DOUBLE_TAP_WINDOW
					_tap_left_timer = 0.0
			jump_pressed = _action_just_pressed(prefix + "jump")
			block_held = _action_pressed(prefix + "block")
			light_pressed = _action_just_pressed(prefix + "light")
			heavy_pressed = _action_just_pressed(prefix + "heavy")
			special_pressed = _action_just_pressed(prefix + "special")

	_clear_ai_triggers()

	# Gravity
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	# State machine
	match _state:
		State.IDLE, State.WALK, State.BLOCK:
			_update_facing_opponent()
			if special_pressed and chi >= SPECIAL_CHI_COST and is_on_floor():
				_start_attack(State.SPECIAL)
			elif heavy_pressed and is_on_floor():
				_start_attack(State.HEAVY)
			elif light_pressed:
				_start_attack(State.LIGHT_1)
			elif block_held and is_on_floor():
				_state = State.BLOCK
				velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
			elif jump_pressed and is_on_floor():
				_state = State.JUMP
				_state_time = 0.0
				velocity.y = JUMP_VELOCITY
				velocity.x = move_dir * MOVE_SPEED
				_spawn_dust_puff(global_position, -move_dir if absf(move_dir) > 0.1 else 0.0, 1.0)
			elif dash_request != 0 and is_on_floor():
				_start_dash(dash_request)
			elif absf(move_dir) > 0.1:
				_state = State.WALK
				velocity.x = move_toward(velocity.x, move_dir * MOVE_SPEED, 36.0 * delta)
			else:
				_state = State.IDLE
				velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)

		State.DASH:
			if not _dash_dust_spawned and _state_time >= 0.07:
				_dash_dust_spawned = true
				_spawn_dust_puff(global_position, -float(_dash_dir), 0.72)
			if _state_time >= 0.09:
				if special_pressed and chi >= SPECIAL_CHI_COST and is_on_floor():
					_start_attack(State.SPECIAL)
				elif heavy_pressed and is_on_floor():
					_start_attack(State.HEAVY)
				elif light_pressed:
					_start_attack(State.LIGHT_1)
				elif jump_pressed and is_on_floor():
					_state = State.JUMP
					_state_time = 0.0
					velocity.y = JUMP_VELOCITY
					velocity.x = float(_dash_dir) * MOVE_SPEED * 1.15
					_spawn_dust_puff(global_position, -float(_dash_dir), 1.05)
				elif block_held and is_on_floor():
					_state = State.BLOCK
					_state_time = 0.0
			if _state == State.DASH:
				var speed_fade: float = lerpf(1.0, 0.45, clampf(_state_time / DASH_DURATION, 0.0, 1.0))
				velocity.x = float(_dash_dir) * DASH_SPEED * speed_fade
				if _state_time >= DASH_DURATION:
					_state = State.IDLE if is_on_floor() else State.JUMP
					_state_time = 0.0

		State.JUMP:
			if (light_pressed or heavy_pressed) and not is_attacking():
				_air_kick_heavy = heavy_pressed
				_start_attack(State.AIR_KICK)
			else:
				velocity.x = move_toward(velocity.x, move_dir * MOVE_SPEED * 0.92, 14.0 * delta)
				if is_on_floor() and _state_time > 0.08:
					_state = State.IDLE
					_state_time = 0.0

		State.AIR_KICK:
			var kick_dmg: float = 12.5 if _air_kick_heavy else 8.5
			var kick_reach: float = 2.02 if _air_kick_heavy else 1.88
			var kick_kb := Vector3(float(facing) * (5.6 if _air_kick_heavy else 3.8), 2.8 if _air_kick_heavy else 1.6, 0.0)
			var kick_stun: float = 0.40 if _air_kick_heavy else 0.30
			var kick_chi: float = 16.0 if _air_kick_heavy else 12.0
			_process_melee_active(0.05, 0.34, kick_dmg, kick_reach, 0.98, 0.90, kick_kb, kick_stun, _air_kick_heavy, kick_chi)
			if is_on_floor() and _state_time > 0.06:
				_state = State.IDLE
				_state_time = 0.0
			elif _state_time >= 0.46:
				_state = State.JUMP
				_state_time = 0.0

		State.LIGHT_1:
			velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			if light_pressed:
				_queued_light = true
			if heavy_pressed:
				_queued_heavy = true
			_process_melee_active(0.07, 0.16, 6.5, 1.68, 1.25, 0.78, Vector3(float(facing) * 2.3, 0.6, 0.0), 0.25, false, 12.0)
			if _queued_light and _state_time >= 0.17:
				_start_attack(State.LIGHT_2)
			elif _queued_heavy and _state_time >= 0.20:
				_start_attack(State.HEAVY)
			elif _state_time >= 0.27:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.LIGHT_2:
			velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			if light_pressed:
				_queued_light = true
			if heavy_pressed:
				_queued_heavy = true
			_process_melee_active(0.08, 0.19, 8.0, 1.82, 1.28, 0.84, Vector3(float(facing) * 2.9, 1.0, 0.0), 0.30, false, 12.0)
			if _queued_light and _state_time >= 0.19:
				_start_attack(State.LIGHT_3)
			elif _queued_heavy and _state_time >= 0.22:
				_start_attack(State.HEAVY)
			elif _state_time >= 0.31:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.LIGHT_3:
			velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
			_process_melee_active(0.13, 0.26, 11.5, 2.08, 1.38, 0.92, Vector3(float(facing) * 5.8, 3.6, 0.0), 0.42, true, 12.0)
			if _state_time >= 0.44:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.HEAVY:
			velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
			_process_melee_active(0.20, 0.35, 18.0, 2.18, 1.18, 0.96, Vector3(float(facing) * 7.2, 3.4, 0.0), 0.48, true, 18.0)
			if _state_time >= 0.56:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0

		State.SPECIAL:
			velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
			if not _projectile_spawned and _state_time >= 0.22:
				_projectile_spawned = true
				_spawn_chi_projectile()
			if _state_time >= 0.54:
				_state = State.IDLE
				_state_time = 0.0

		State.HITSTUN:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			if _state_time >= _hitstun_duration:
				_state = State.IDLE if is_on_floor() else State.JUMP
				_state_time = 0.0
				if opponent != null and is_instance_valid(opponent):
					opponent.combo_count = 0

		State.KO:
			if is_on_floor() and _state_time > 0.2:
				velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
				if not _ko_settled:
					_ko_settled = true
					_spawn_hit_sparks(global_position + Vector3(0.0, 0.15, 0.0), Color(0.95, 0.88, 0.72), false)

	move_and_slide()

	# Landing dust puff
	var on_floor_now: bool = is_on_floor()
	if not _was_on_floor and on_floor_now and _state != State.KO:
		_spawn_dust_puff(global_position, 0.0, 1.15)
	_was_on_floor = on_floor_now

	# Prevent fighters overlapping awkwardly on the ground
	if opponent != null and is_instance_valid(opponent) and _state != State.KO and opponent._state != State.KO:
		var dx: float = global_position.x - opponent.global_position.x
		var dy: float = absf(global_position.y - opponent.global_position.y)
		if absf(dx) < 0.78 and dy < 1.1:
			var push_dir: float = 1.0 if dx >= 0.0 else -1.0
			if absf(dx) < 0.01:
				push_dir = 1.0 if player_id == 2 else -1.0
			var overlap: float = (0.78 - absf(dx)) * 0.5
			global_position.x += push_dir * overlap

	# Arena bounds & 2.5D Z lock
	global_position.x = clampf(global_position.x, STAGE_MIN_X, STAGE_MAX_X)
	global_position.z = 0.0


func _start_dash(dir: int) -> void:
	_state = State.DASH
	_state_time = 0.0
	_dash_dir = 1 if dir >= 0 else -1
	_dash_cooldown = DASH_COOLDOWN
	_dash_dust_spawned = false
	velocity.x = float(_dash_dir) * DASH_SPEED
	_spawn_dust_puff(global_position, -float(_dash_dir), 1.35)


func _start_attack(new_state: State) -> void:
	_state = new_state
	_state_time = 0.0
	_attack_has_hit = false
	_queued_light = false
	_queued_heavy = false
	_projectile_spawned = false

	match new_state:
		State.LIGHT_1:
			velocity.x = float(facing) * 2.4
		State.LIGHT_2:
			velocity.x = float(facing) * 3.1
		State.LIGHT_3:
			velocity.x = float(facing) * 4.2
			if is_on_floor():
				velocity.y = 3.2
		State.AIR_KICK:
			velocity.x = float(facing) * (7.2 if _air_kick_heavy else 6.4)
			velocity.y = maxf(velocity.y, 1.9 if _air_kick_heavy else 1.4)
		State.HEAVY:
			velocity.x = float(facing) * 5.2
		State.SPECIAL:
			chi = maxf(0.0, chi - SPECIAL_CHI_COST)
			chi_changed.emit(player_id, chi, max_chi)
			velocity.x = 0.0


func _process_melee_active(
	start_t: float,
	end_t: float,
	damage: float,
	reach_x: float,
	height_y: float,
	radius: float,
	knockback: Vector3,
	hitstun: float,
	is_heavy: bool,
	chi_gain: float
) -> void:
	if _attack_has_hit or _state_time < start_t or _state_time > end_t:
		return
	if opponent == null or not is_instance_valid(opponent) or opponent.is_ko():
		return

	var strike_pos: Vector3 = global_position + Vector3(float(facing) * reach_x * 0.65, height_y, 0.0)
	var opp_center: Vector3 = opponent.global_position + Vector3(0.0, 1.0, 0.0)

	# Generous 2.5D fighting-game distance & height check
	var dx: float = (opponent.global_position.x - global_position.x) * float(facing)
	var dy: float = absf(opp_center.y - strike_pos.y)
	if dx >= -0.25 and dx <= reach_x and dy <= radius + 0.55:
		_attack_has_hit = true
		var hit_pos: Vector3 = (strike_pos + opp_center) * 0.5
		hit_pos.z = 0.0
		var was_blocking: bool = opponent.is_blocking()
		opponent.apply_hit(damage, knockback, hitstun, is_heavy, self, hit_pos)
		if not was_blocking:
			_add_chi(chi_gain)


func _spawn_chi_projectile() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var proj := CHI_PROJECTILE_SCRIPT.new()
	host.add_child(proj)
	proj.global_position = global_position + Vector3(float(facing) * 0.95, 1.18, 0.0)
	proj.setup(self, opponent, facing, chi_color, 16.0)
	_spawn_hit_sparks(proj.global_position, chi_color.lightened(0.3), true)


func _add_chi(amount: float) -> void:
	var new_chi: float = clampf(chi + amount, 0.0, max_chi)
	if not is_equal_approx(new_chi, chi):
		chi = new_chi
		chi_changed.emit(player_id, chi, max_chi)


func _update_facing_opponent() -> void:
	if opponent != null and is_instance_valid(opponent):
		var dx: float = opponent.global_position.x - global_position.x
		if absf(dx) > 0.08:
			facing = 1 if dx >= 0.0 else -1


func _clear_ai_triggers() -> void:
	_ai_jump = false
	_ai_light = false
	_ai_heavy = false
	_ai_special = false


func _action_pressed(action_name: String) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_pressed(action_name)


func _action_just_pressed(action_name: String) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_just_pressed(action_name)


# --- Procedural 3D Articulated Shaolin Monk Visual Rig ---

func _build_visual_rig() -> void:
	_hit_flash_mat = StandardMaterial3D.new()
	_hit_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hit_flash_mat.albedo_color = Color(1.0, 0.98, 0.92)

	var robe_mat := _make_mat(robe_color, 0.78)
	var sash_mat := _make_mat(sash_color, 0.72)
	var skin_mat := _make_mat(Color(0.88, 0.68, 0.52), 0.62)
	var cream_mat := _make_mat(Color(0.92, 0.87, 0.75), 0.82)
	var shoe_mat := _make_mat(Color(0.14, 0.12, 0.11), 0.75)
	var bead_mat := _make_mat(Color(0.36, 0.20, 0.10), 0.45)
	var eye_mat := _make_mat(Color(0.08, 0.07, 0.06), 0.3)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	# Hips root
	_hips = Node3D.new()
	_hips.name = "Hips"
	_hips.position = Vector3(0.0, 0.88, 0.0)
	_visual_root.add_child(_hips)

	# Flowing Shaolin robe skirt
	var skirt := _add_cylinder(_hips, "RobeSkirt", 0.21, 0.32, 0.42, robe_mat, Vector3(0.0, -0.10, 0.0))
	skirt.scale = Vector3(0.92, 1.0, 1.12)

	# Sash belt
	var belt := _add_cylinder(_hips, "SashBelt", 0.245, 0.255, 0.11, sash_mat, Vector3(0.0, 0.06, 0.0))
	belt.scale = Vector3(0.95, 1.0, 1.15)

	# Swaying sash tails
	_sash_tail_a = Node3D.new()
	_sash_tail_a.position = Vector3(-0.20, 0.05, 0.12)
	_hips.add_child(_sash_tail_a)
	_add_box(_sash_tail_a, "SashTailA", Vector3(0.05, 0.34, 0.09), sash_mat, Vector3(-0.02, -0.17, 0.0))

	_sash_tail_b = Node3D.new()
	_sash_tail_b.position = Vector3(-0.20, 0.05, -0.10)
	_hips.add_child(_sash_tail_b)
	_add_box(_sash_tail_b, "SashTailB", Vector3(0.045, 0.28, 0.08), sash_mat, Vector3(-0.02, -0.14, 0.0))

	# Torso
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0.0, 0.08, 0.0)
	_hips.add_child(_torso)

	var chest := _add_cylinder(_torso, "Chest", 0.26, 0.21, 0.50, robe_mat, Vector3(0.0, 0.25, 0.0))
	chest.scale = Vector3(0.86, 1.0, 1.18)

	# Inner tunic collar & crossed Shaolin sash lapels
	_add_box(_torso, "InnerTunic", Vector3(0.06, 0.24, 0.16), cream_mat, Vector3(0.20, 0.39, 0.0))
	var lapel_l := _add_box(_torso, "LapelL", Vector3(0.05, 0.32, 0.065), sash_mat, Vector3(0.215, 0.33, -0.075))
	lapel_l.rotation_degrees = Vector3(26.0, 0.0, 0.0)
	var lapel_r := _add_box(_torso, "LapelR", Vector3(0.05, 0.32, 0.065), sash_mat, Vector3(0.215, 0.33, 0.075))
	lapel_r.rotation_degrees = Vector3(-26.0, 0.0, 0.0)

	# Wooden prayer bead necklace
	var beads_root := Node3D.new()
	beads_root.name = "PrayerBeads"
	beads_root.position = Vector3(0.03, 0.44, 0.0)
	beads_root.rotation_degrees = Vector3(0.0, 0.0, -32.0)
	_torso.add_child(beads_root)
	var bead_count: int = 12
	for i in range(bead_count):
		var a: float = (float(i) / float(bead_count)) * TAU
		var r_bead: float = 0.048 if i == 0 else 0.034
		var b_pos := Vector3(cos(a) * 0.21, 0.0, sin(a) * 0.21)
		_add_sphere(beads_root, "Bead_%d" % i, r_bead, bead_mat, b_pos)

	# Head
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0.0, 0.56, 0.0)
	_torso.add_child(_head)

	var skull := _add_sphere(_head, "Skull", 0.175, skin_mat, Vector3(0.0, 0.13, 0.0))
	skull.scale = Vector3(1.0, 1.08, 0.96)

	# Neck
	_add_cylinder(_head, "Neck", 0.075, 0.088, 0.12, skin_mat, Vector3(0.0, 0.0, 0.0))

	# Focused brow band
	var band := _add_cylinder(_head, "BrowBand", 0.178, 0.178, 0.048, sash_mat, Vector3(0.0, 0.195, 0.0))
	band.scale = Vector3(1.02, 1.0, 0.98)
	var knot_a := _add_box(_head, "BandTailA", Vector3(0.14, 0.035, 0.04), sash_mat, Vector3(-0.21, 0.16, 0.03))
	knot_a.rotation_degrees = Vector3(0.0, 12.0, 28.0)
	var knot_b := _add_box(_head, "BandTailB", Vector3(0.12, 0.032, 0.04), sash_mat, Vector3(-0.20, 0.14, -0.03))
	knot_b.rotation_degrees = Vector3(0.0, -12.0, 42.0)

	# Eyes & determined brows
	_add_sphere(_head, "LeftEye", 0.02, eye_mat, Vector3(0.155, 0.145, -0.058))
	_add_sphere(_head, "RightEye", 0.02, eye_mat, Vector3(0.155, 0.145, 0.058))
	var brow_l := _add_box(_head, "LeftBrow", Vector3(0.02, 0.016, 0.055), eye_mat, Vector3(0.16, 0.172, -0.058))
	brow_l.rotation_degrees = Vector3(18.0, 0.0, 0.0)
	var brow_r := _add_box(_head, "RightBrow", Vector3(0.02, 0.016, 0.055), eye_mat, Vector3(0.16, 0.172, 0.058))
	brow_r.rotation_degrees = Vector3(-18.0, 0.0, 0.0)

	# Ears
	_add_sphere(_head, "LeftEar", 0.04, skin_mat, Vector3(-0.01, 0.13, -0.165))
	_add_sphere(_head, "RightEar", 0.04, skin_mat, Vector3(-0.01, 0.13, 0.165))

	# Chi Aura Materials
	_left_aura_mat = StandardMaterial3D.new()
	_left_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_left_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_left_aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_left_aura_mat.albedo_color = Color(chi_color.r, chi_color.g, chi_color.b, 0.0)

	_right_aura_mat = StandardMaterial3D.new()
	_right_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_right_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_right_aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_right_aura_mat.albedo_color = Color(chi_color.r, chi_color.g, chi_color.b, 0.0)

	# Left Arm
	_left_arm = Node3D.new()
	_left_arm.name = "LeftArm"
	_left_arm.position = Vector3(0.0, 0.44, -0.29)
	_torso.add_child(_left_arm)
	_add_sphere(_left_arm, "LShoulder", 0.105, robe_mat, Vector3.ZERO)
	_add_cylinder(_left_arm, "LUpperArm", 0.088, 0.075, 0.28, robe_mat, Vector3(0.0, -0.14, 0.0))

	_left_elbow = Node3D.new()
	_left_elbow.name = "LeftElbow"
	_left_elbow.position = Vector3(0.0, -0.28, 0.0)
	_left_arm.add_child(_left_elbow)
	_add_cylinder(_left_elbow, "LForearm", 0.068, 0.056, 0.26, skin_mat, Vector3(0.0, -0.13, 0.0))
	_add_cylinder(_left_elbow, "LWristWrap", 0.066, 0.064, 0.09, cream_mat, Vector3(0.0, -0.21, 0.0))
	_add_sphere(_left_elbow, "LeftFist", 0.082, skin_mat, Vector3(0.0, -0.29, 0.0))
	_left_chi_aura = _add_sphere_fx(_left_elbow, "LeftChiAura", 0.18, _left_aura_mat, Vector3(0.0, -0.29, 0.0))

	# Right Arm
	_right_arm = Node3D.new()
	_right_arm.name = "RightArm"
	_right_arm.position = Vector3(0.0, 0.44, 0.29)
	_torso.add_child(_right_arm)
	_add_sphere(_right_arm, "RShoulder", 0.105, robe_mat, Vector3.ZERO)
	_add_cylinder(_right_arm, "RUpperArm", 0.088, 0.075, 0.28, robe_mat, Vector3(0.0, -0.14, 0.0))

	_right_elbow = Node3D.new()
	_right_elbow.name = "RightElbow"
	_right_elbow.position = Vector3(0.0, -0.28, 0.0)
	_right_arm.add_child(_right_elbow)
	_add_cylinder(_right_elbow, "RForearm", 0.068, 0.056, 0.26, skin_mat, Vector3(0.0, -0.13, 0.0))
	_add_cylinder(_right_elbow, "RWristWrap", 0.066, 0.064, 0.09, cream_mat, Vector3(0.0, -0.21, 0.0))
	_add_sphere(_right_elbow, "RightFist", 0.082, skin_mat, Vector3(0.0, -0.29, 0.0))
	_right_chi_aura = _add_sphere_fx(_right_elbow, "RightChiAura", 0.18, _right_aura_mat, Vector3(0.0, -0.29, 0.0))

	# Left Leg
	_left_leg = Node3D.new()
	_left_leg.name = "LeftLeg"
	_left_leg.position = Vector3(0.0, -0.04, -0.14)
	_hips.add_child(_left_leg)
	_add_cylinder(_left_leg, "LThigh", 0.125, 0.105, 0.40, robe_mat, Vector3(0.0, -0.20, 0.0))

	_left_knee = Node3D.new()
	_left_knee.name = "LeftKnee"
	_left_knee.position = Vector3(0.0, -0.40, 0.0)
	_left_leg.add_child(_left_knee)
	_add_cylinder(_left_knee, "LShinWrap", 0.082, 0.068, 0.36, cream_mat, Vector3(0.0, -0.18, 0.0))
	_add_cylinder(_left_knee, "LAnkleBand", 0.078, 0.074, 0.06, sash_mat, Vector3(0.0, -0.31, 0.0))
	_add_box(_left_knee, "LeftShoe", Vector3(0.24, 0.09, 0.12), shoe_mat, Vector3(0.06, -0.39, 0.0))

	# Right Leg
	_right_leg = Node3D.new()
	_right_leg.name = "RightLeg"
	_right_leg.position = Vector3(0.0, -0.04, 0.14)
	_hips.add_child(_right_leg)
	_add_cylinder(_right_leg, "RThigh", 0.125, 0.105, 0.40, robe_mat, Vector3(0.0, -0.20, 0.0))

	_right_knee = Node3D.new()
	_right_knee.name = "RightKnee"
	_right_knee.position = Vector3(0.0, -0.40, 0.0)
	_right_leg.add_child(_right_knee)
	_add_cylinder(_right_knee, "RShinWrap", 0.082, 0.068, 0.36, cream_mat, Vector3(0.0, -0.18, 0.0))
	_add_cylinder(_right_knee, "RAnkleBand", 0.078, 0.074, 0.06, sash_mat, Vector3(0.0, -0.31, 0.0))
	_add_box(_right_knee, "RightShoe", Vector3(0.24, 0.09, 0.12), shoe_mat, Vector3(0.06, -0.39, 0.0))

	# Golden translucent Chi Block Shield
	_block_shield_mat = StandardMaterial3D.new()
	_block_shield_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_block_shield_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_block_shield_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_block_shield_mat.albedo_color = Color(chi_color.r, chi_color.g, chi_color.b, 0.34)
	_block_shield = _add_sphere_fx(_visual_root, "BlockShield", 0.68, _block_shield_mat, Vector3(0.32, 1.08, 0.0))
	_block_shield.scale = Vector3(0.62, 1.25, 1.05)
	_block_shield.visible = false

	# Heavy / Special Chi Charge Aura
	_chi_charge_mat = StandardMaterial3D.new()
	_chi_charge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_chi_charge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_chi_charge_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_chi_charge_mat.albedo_color = Color(chi_color.r, chi_color.g, chi_color.b, 0.32)
	_chi_charge_aura = _add_sphere_fx(_torso, "ChiChargeAura", 0.56, _chi_charge_mat, Vector3(0.18, 0.25, 0.0))
	_chi_charge_aura.visible = false

	# Grounded contact shadow disc (tracks fighter X at y = 0.015)
	_contact_shadow_mat = StandardMaterial3D.new()
	_contact_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_contact_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_contact_shadow_mat.albedo_color = Color(0.05, 0.03, 0.02, 0.42)
	_contact_shadow = MeshInstance3D.new()
	_contact_shadow.name = "ContactShadow"
	var shadow_cyl := CylinderMesh.new()
	shadow_cyl.top_radius = 0.54
	shadow_cyl.bottom_radius = 0.54
	shadow_cyl.height = 0.01
	shadow_cyl.radial_segments = 16
	_contact_shadow.mesh = shadow_cyl
	_contact_shadow.material_override = _contact_shadow_mat
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact_shadow.top_level = true
	add_child(_contact_shadow)
	_contact_shadow.global_position = Vector3(global_position.x, 0.015, 0.0)


# --- Procedural State Animations ---

func _process(delta: float) -> void:
	_anim_time += delta
	if _visual_root == null:
		return

	# Smooth facing rotation
	var target_yaw: float = 0.0 if facing >= 0 else PI
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, minf(1.0, delta * 22.0))

	# Default target pose
	var hips_pos := Vector3(0.0, 0.88, 0.0)
	var hips_rot := Vector3.ZERO
	var torso_rot := Vector3.ZERO
	var head_rot := Vector3.ZERO
	var l_arm_rot := Vector3(0.0, 0.0, 0.55)
	var l_elb_rot := Vector3(0.0, 0.0, 1.15)
	var r_arm_rot := Vector3(0.0, 0.0, 0.92)
	var r_elb_rot := Vector3(0.0, 0.0, 1.05)
	var l_leg_rot := Vector3(0.0, 0.0, -0.18)
	var l_knee_rot := Vector3(0.0, 0.0, -0.18)
	var r_leg_rot := Vector3(0.0, 0.0, 0.22)
	var r_knee_rot := Vector3(0.0, 0.0, -0.22)

	var l_aura: float = 0.0
	var r_aura: float = 0.0
	var show_shield: bool = false
	var show_charge: bool = false
	var charge_scale: float = 1.0
	var blend: float = 16.0

	match _state:
		State.IDLE:
			var b: float = sin(_anim_time * 4.2)
			hips_pos.y = 0.84 + b * 0.025
			torso_rot = Vector3(0.0, -0.22, -0.06 + b * 0.02)
			head_rot = Vector3(0.0, 0.18, 0.05)
			l_arm_rot = Vector3(-0.18, 0.0, 0.72 + b * 0.06)
			l_elb_rot = Vector3(0.0, 0.0, 1.25)
			r_arm_rot = Vector3(0.18, 0.0, 1.08 - b * 0.05)
			r_elb_rot = Vector3(0.0, 0.0, 1.12)
			l_leg_rot = Vector3(0.0, 0.0, -0.26)
			l_knee_rot = Vector3(0.0, 0.0, -0.28)
			r_leg_rot = Vector3(0.0, 0.0, 0.30)
			r_knee_rot = Vector3(0.0, 0.0, -0.32)

		State.WALK:
			var s: float = sin(_anim_time * 11.5)
			hips_pos.y = 0.85 + absf(s) * 0.045
			torso_rot = Vector3(0.0, -0.18, -0.14)
			head_rot = Vector3(0.0, 0.14, 0.10)
			l_arm_rot = Vector3(-0.15, 0.0, 0.65 - s * 0.32)
			l_elb_rot = Vector3(0.0, 0.0, 1.18)
			r_arm_rot = Vector3(0.15, 0.0, 0.92 + s * 0.32)
			r_elb_rot = Vector3(0.0, 0.0, 1.08)
			l_leg_rot = Vector3(0.0, 0.0, s * 0.56)
			l_knee_rot = Vector3(0.0, 0.0, -maxf(0.08, -s * 0.55))
			r_leg_rot = Vector3(0.0, 0.0, -s * 0.56)
			r_knee_rot = Vector3(0.0, 0.0, -maxf(0.08, s * 0.55))

		State.DASH:
			var forward_dash: bool = (_dash_dir == facing)
			var lean_dir: float = -1.0 if forward_dash else 1.0
			hips_pos.y = 0.72
			torso_rot = Vector3(0.0, 0.0, 0.42 * lean_dir)
			head_rot = Vector3(0.0, 0.0, -0.26 * lean_dir)
			l_arm_rot = Vector3(-0.22, 0.0, -0.78 * (1.0 if forward_dash else -0.6))
			l_elb_rot = Vector3(0.0, 0.0, 0.82)
			r_arm_rot = Vector3(0.22, 0.0, -0.64 * (1.0 if forward_dash else -0.8))
			r_elb_rot = Vector3(0.0, 0.0, 0.96)
			l_leg_rot = Vector3(0.0, 0.0, -0.68 * lean_dir)
			l_knee_rot = Vector3(0.0, 0.0, -0.58)
			r_leg_rot = Vector3(0.0, 0.0, 0.54 * lean_dir)
			r_knee_rot = Vector3(0.0, 0.0, -0.45)
			l_aura = 0.32
			r_aura = 0.32
			blend = 30.0

		State.JUMP:
			hips_pos.y = 0.96
			torso_rot = Vector3(0.0, 0.0, -0.22)
			l_arm_rot = Vector3(-0.2, 0.0, 1.35)
			l_elb_rot = Vector3(0.0, 0.0, 0.95)
			r_arm_rot = Vector3(0.25, 0.0, -0.65)
			r_elb_rot = Vector3(0.0, 0.0, 0.85)
			# Tucked flying kick pose
			l_leg_rot = Vector3(0.0, 0.0, 1.25)
			l_knee_rot = Vector3(0.0, 0.0, -0.18)
			r_leg_rot = Vector3(0.0, 0.0, 0.55)
			r_knee_rot = Vector3(0.0, 0.0, -1.65)

		State.AIR_KICK: # Flying Shaolin Kick
			hips_pos.y = 0.98
			hips_rot = Vector3(0.0, 0.0, 0.36)
			torso_rot = Vector3(0.0, 0.16, 0.24)
			head_rot = Vector3(0.0, -0.14, -0.22)
			# Extended front kicking leg, tucked rear leg
			r_leg_rot = Vector3(0.0, 0.0, 1.32)
			r_knee_rot = Vector3(0.0, 0.0, -0.06)
			l_leg_rot = Vector3(0.0, 0.0, 0.32)
			l_knee_rot = Vector3(0.0, 0.0, -1.78)
			# Martial balance arms
			l_arm_rot = Vector3(-0.28, 0.0, -0.92)
			l_elb_rot = Vector3(0.0, 0.0, 0.65)
			r_arm_rot = Vector3(0.24, 0.0, 1.28)
			r_elb_rot = Vector3(0.0, 0.0, 0.82)
			if _air_kick_heavy:
				show_charge = true
				charge_scale = 0.88
			l_aura = 0.62 if _air_kick_heavy else 0.38
			r_aura = 0.86 if _air_kick_heavy else 0.58
			blend = 28.0

		State.BLOCK:
			hips_pos.y = 0.80
			torso_rot = Vector3(0.0, 0.0, 0.14)
			head_rot = Vector3(0.0, 0.0, -0.10)
			# Crossed forearms guard
			l_arm_rot = Vector3(-0.48, 0.28, 1.32)
			l_elb_rot = Vector3(0.0, 0.0, 1.48)
			r_arm_rot = Vector3(0.48, -0.28, 1.38)
			r_elb_rot = Vector3(0.0, 0.0, 1.48)
			l_leg_rot = Vector3(0.0, 0.0, -0.32)
			l_knee_rot = Vector3(0.0, 0.0, -0.35)
			r_leg_rot = Vector3(0.0, 0.0, 0.34)
			r_knee_rot = Vector3(0.0, 0.0, -0.38)
			show_shield = true
			l_aura = 0.35
			r_aura = 0.35

		State.LIGHT_1: # Fast Lead Jab
			var p: float = clampf(_state_time / 0.27, 0.0, 1.0)
			var ext: float = sin(p * PI)
			hips_pos.y = 0.84
			torso_rot = Vector3(0.0, 0.35 * ext, -0.16 * ext)
			r_arm_rot = Vector3(0.0, 0.0, lerpf(0.95, 1.62, ext))
			r_elb_rot = Vector3(0.0, 0.0, lerpf(1.10, 0.08, ext))
			l_arm_rot = Vector3(-0.2, 0.0, 0.70 - 0.35 * ext)
			l_elb_rot = Vector3(0.0, 0.0, 1.35)
			r_aura = 0.78 * ext
			blend = 28.0

		State.LIGHT_2: # Backfist / Palm Strike
			var p: float = clampf(_state_time / 0.31, 0.0, 1.0)
			var ext: float = sin(p * PI)
			hips_pos.y = 0.83
			torso_rot = Vector3(0.0, -0.45 * ext, -0.20 * ext)
			l_arm_rot = Vector3(0.0, 0.0, lerpf(0.75, 1.68, ext))
			l_elb_rot = Vector3(0.0, 0.0, lerpf(1.15, 0.06, ext))
			r_arm_rot = Vector3(0.22, 0.0, 0.60 - 0.45 * ext)
			r_elb_rot = Vector3(0.0, 0.0, 1.25)
			l_aura = 0.88 * ext
			blend = 28.0

		State.LIGHT_3: # Spinning High Kick!
			var p: float = clampf(_state_time / 0.44, 0.0, 1.0)
			var ext: float = sin(p * PI)
			hips_pos.y = 0.96 + ext * 0.14
			hips_rot = Vector3(0.0, p * TAU, 0.32 * ext)
			torso_rot = Vector3(0.0, 0.0, 0.18 * ext)
			r_leg_rot = Vector3(0.0, 0.0, lerpf(0.25, 1.72, ext))
			r_knee_rot = Vector3(0.0, 0.0, lerpf(-0.25, -0.04, ext))
			l_leg_rot = Vector3(0.0, 0.0, -0.35 * ext)
			l_knee_rot = Vector3(0.0, 0.0, -0.45 * ext)
			l_arm_rot = Vector3(-0.35, 0.0, 0.6)
			r_arm_rot = Vector3(0.35, 0.0, -0.45)
			l_aura = 0.72 * ext
			r_aura = 0.72 * ext
			blend = 24.0

		State.HEAVY: # Double-Palm Chi Thrust
			var p: float = clampf(_state_time / 0.56, 0.0, 1.0)
			show_charge = true
			if p < 0.35:
				var w: float = p / 0.35
				hips_pos.y = 0.78
				torso_rot = Vector3(0.0, 0.0, 0.28 * w)
				l_arm_rot = Vector3(-0.35, 0.0, lerpf(0.7, -0.55, w))
				l_elb_rot = Vector3(0.0, 0.0, 1.45)
				r_arm_rot = Vector3(0.35, 0.0, lerpf(0.9, -0.55, w))
				r_elb_rot = Vector3(0.0, 0.0, 1.45)
				charge_scale = 0.65 + w * 0.75
				l_aura = 0.85 * w
				r_aura = 0.85 * w
			else:
				var t: float = clampf((p - 0.35) / 0.25, 0.0, 1.0)
				var recover: float = 1.0 - clampf((p - 0.65) / 0.35, 0.0, 1.0)
				var thrust: float = t * recover
				hips_pos.y = 0.82
				torso_rot = Vector3(0.0, 0.0, -0.32 * thrust)
				l_arm_rot = Vector3(-0.18, 0.0, lerpf(-0.55, 1.62, t) * recover + 0.65 * (1.0 - recover))
				l_elb_rot = Vector3(0.0, 0.0, lerpf(1.45, 0.05, thrust))
				r_arm_rot = Vector3(0.18, 0.0, lerpf(-0.55, 1.62, t) * recover + 0.85 * (1.0 - recover))
				r_elb_rot = Vector3(0.0, 0.0, lerpf(1.45, 0.05, thrust))
				charge_scale = 1.45 * recover + 0.1
				l_aura = 1.0 * recover
				r_aura = 1.0 * recover
			blend = 24.0

		State.SPECIAL: # Dragon/Tiger Chi Wave
			var p: float = clampf(_state_time / 0.54, 0.0, 1.0)
			show_charge = true
			if p < 0.40:
				var w: float = p / 0.40
				hips_pos.y = 0.79
				torso_rot = Vector3(0.0, -0.25 * w, 0.22 * w)
				l_arm_rot = Vector3(-0.22, 0.0, -0.45 * w)
				l_elb_rot = Vector3(0.0, 0.0, 1.65)
				r_arm_rot = Vector3(0.22, 0.0, -0.45 * w)
				r_elb_rot = Vector3(0.0, 0.0, 1.65)
				charge_scale = 0.8 + w * 0.9
				l_aura = 1.0
				r_aura = 1.0
			else:
				var r: float = clampf((p - 0.40) / 0.20, 0.0, 1.0)
				hips_pos.y = 0.84
				torso_rot = Vector3(0.0, 0.0, -0.28 * (1.0 - (p - 0.40) * 0.8))
				l_arm_rot = Vector3(-0.14, 0.0, lerpf(-0.45, 1.66, r))
				l_elb_rot = Vector3(0.0, 0.0, lerpf(1.65, 0.06, r))
				r_arm_rot = Vector3(0.14, 0.0, lerpf(-0.45, 1.66, r))
				r_elb_rot = Vector3(0.0, 0.0, lerpf(1.65, 0.06, r))
				charge_scale = maxf(0.2, 1.7 * (1.0 - p))
				l_aura = 1.0 * (1.0 - p * 0.5)
				r_aura = 1.0 * (1.0 - p * 0.5)
			blend = 24.0

		State.HITSTUN:
			hips_pos.y = 0.84
			hips_rot = Vector3(0.0, 0.0, 0.26)
			torso_rot = Vector3(0.0, 0.0, 0.34)
			head_rot = Vector3(0.0, 0.0, 0.30)
			l_arm_rot = Vector3(-0.35, 0.0, -0.30)
			l_elb_rot = Vector3(0.0, 0.0, 0.65)
			r_arm_rot = Vector3(0.35, 0.0, -0.35)
			r_elb_rot = Vector3(0.0, 0.0, 0.65)
			blend = 28.0

		State.KO:
			var f: float = clampf(_state_time / 0.55, 0.0, 1.0)
			hips_pos.y = lerpf(0.86, 0.20, f)
			hips_rot = Vector3(0.0, 0.0, lerpf(0.25, 1.54, f))
			torso_rot = Vector3(0.0, 0.0, 0.14)
			head_rot = Vector3(0.0, 0.0, 0.20)
			l_arm_rot = Vector3(-0.45, 0.0, -0.75 * f)
			l_elb_rot = Vector3(0.0, 0.0, 0.35)
			r_arm_rot = Vector3(0.45, 0.0, 0.65 * f)
			r_elb_rot = Vector3(0.0, 0.0, 0.25)
			l_leg_rot = Vector3(0.0, 0.0, -0.15)
			r_leg_rot = Vector3(0.0, 0.0, 0.12)
			blend = 14.0

	var w: float = minf(1.0, delta * blend)
	_hips.position = _hips.position.lerp(hips_pos, w)
	_hips.rotation = _hips.rotation.lerp(hips_rot, w)
	_torso.rotation = _torso.rotation.lerp(torso_rot, w)
	_head.rotation = _head.rotation.lerp(head_rot, w)
	_left_arm.rotation = _left_arm.rotation.lerp(l_arm_rot, w)
	_left_elbow.rotation = _left_elbow.rotation.lerp(l_elb_rot, w)
	_right_arm.rotation = _right_arm.rotation.lerp(r_arm_rot, w)
	_right_elbow.rotation = _right_elbow.rotation.lerp(r_elb_rot, w)
	_left_leg.rotation = _left_leg.rotation.lerp(l_leg_rot, w)
	_left_knee.rotation = _left_knee.rotation.lerp(l_knee_rot, w)
	_right_leg.rotation = _right_leg.rotation.lerp(r_leg_rot, w)
	_right_knee.rotation = _right_knee.rotation.lerp(r_knee_rot, w)

	# Swaying sash tails based on movement speed
	var speed_sway: float = clampf(absf(velocity.x) * 0.11, 0.0, 0.72)
	_sash_tail_a.rotation.z = -0.15 - speed_sway + sin(_anim_time * 7.5) * 0.12
	_sash_tail_b.rotation.z = -0.12 - speed_sway * 0.85 + cos(_anim_time * 6.8) * 0.12

	# Fist chi aura glow
	if _left_aura_mat != null:
		_left_aura_mat.albedo_color.a = l_aura * 0.72
		_left_chi_aura.visible = l_aura > 0.04
		var ls: float = 0.7 + l_aura * 0.65
		_left_chi_aura.scale = Vector3(ls, ls, ls)
	if _right_aura_mat != null:
		_right_aura_mat.albedo_color.a = r_aura * 0.72
		_right_chi_aura.visible = r_aura > 0.04
		var rs: float = 0.7 + r_aura * 0.65
		_right_chi_aura.scale = Vector3(rs, rs, rs)

	# Golden chi shield
	if _block_shield != null:
		_block_shield.visible = show_shield
		if show_shield:
			var flash_boost: float = 0.45 if _shield_flash_timer > 0.0 else 0.0
			_block_shield_mat.albedo_color = Color(chi_color.r, chi_color.g, chi_color.b, 0.30 + flash_boost)
			var sp: float = 1.0 + sin(_anim_time * 18.0) * 0.04
			_block_shield.scale = Vector3(0.62 * sp, 1.25 * sp, 1.05 * sp)

	# Charge aura
	if _chi_charge_aura != null:
		_chi_charge_aura.visible = show_charge
		if show_charge:
			_chi_charge_aura.scale = Vector3.ONE * charge_scale
			_chi_charge_mat.albedo_color = Color(chi_color.r, chi_color.g, chi_color.b, 0.28)

	# Grounded contact shadow disc
	if _contact_shadow != null and _contact_shadow_mat != null:
		var height: float = maxf(0.0, global_position.y)
		var height_t: float = clampf(height / 2.6, 0.0, 1.0)
		var s_base: float = lerpf(1.0, 0.50, height_t)
		var ko_stretch: float = 1.65 if _state == State.KO else 1.0
		_contact_shadow.global_position = Vector3(global_position.x, 0.015, 0.0)
		_contact_shadow.scale = Vector3(s_base * ko_stretch, 1.0, s_base * 0.85)
		_contact_shadow_mat.albedo_color.a = lerpf(0.42, 0.16, height_t)


# --- Visual Helpers ---

func _set_hit_flash(enabled: bool) -> void:
	for mesh in _body_meshes:
		if is_instance_valid(mesh):
			mesh.material_override = _hit_flash_mat if enabled else null


func _spawn_hit_sparks(pos: Vector3, spark_color: Color, heavy: bool) -> void:
	var host: Node = get_parent()
	if host == null:
		return

	var root := Node3D.new()
	host.add_child(root)
	root.global_position = pos

	var tween := host.create_tween()
	tween.set_parallel(true)

	# Bright central impact flash
	var flash := MeshInstance3D.new()
	var flash_sphere := SphereMesh.new()
	flash_sphere.radius = 0.42 if heavy else 0.24
	flash_sphere.height = flash_sphere.radius * 2.0
	flash.mesh = flash_sphere
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.albedo_color = Color(1.0, 0.96, 0.85, 0.95)
	flash.material_override = flash_mat
	root.add_child(flash)
	tween.tween_property(flash, "scale", Vector3.ONE * (1.85 if heavy else 1.35), 0.16)
	tween.tween_property(flash_mat, "albedo_color:a", 0.0, 0.16)

	# Fast-expanding low-poly hit shockwave ring oriented toward the camera on heavy / chi impacts
	if heavy:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.18
		torus.outer_radius = 0.30
		torus.rings = 16
		torus.ring_segments = 8
		ring.mesh = torus
		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var rc: Color = spark_color.lightened(0.28)
		ring_mat.albedo_color = Color(rc.r, rc.g, rc.b, 0.92)
		ring.material_override = ring_mat
		root.add_child(ring)
		var vp: Viewport = get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cam != null:
			ring.look_at(cam.global_position, Vector3.UP)
			ring.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		else:
			ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		ring.scale = Vector3.ONE * 0.45
		tween.tween_property(ring, "scale", Vector3.ONE * 3.45, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(ring_mat, "albedo_color:a", 0.0, 0.24).set_ease(Tween.EASE_IN)

	var count: int = 16 if heavy else 9
	for i in range(count):
		var spark := MeshInstance3D.new()
		var s_mesh := SphereMesh.new()
		s_mesh.radius = randf_range(0.045, 0.105 if heavy else 0.08)
		s_mesh.height = s_mesh.radius * 2.0
		s_mesh.radial_segments = 8
		s_mesh.rings = 5
		spark.mesh = s_mesh

		var s_mat := StandardMaterial3D.new()
		s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var c: Color = spark_color.lightened(randf_range(0.0, 0.45))
		s_mat.albedo_color = Color(c.r, c.g, c.b, 1.0)
		spark.material_override = s_mat
		root.add_child(spark)

		var angle: float = randf() * TAU
		var dist: float = randf_range(0.75, 1.75) if heavy else randf_range(0.45, 1.05)
		var target_pos := Vector3(cos(angle) * dist, sin(angle) * dist, randf_range(-0.35, 0.35))
		var dur: float = randf_range(0.16, 0.30)
		tween.tween_property(spark, "position", target_pos, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(spark, "scale", Vector3.ONE * 0.08, dur)
		tween.tween_property(s_mat, "albedo_color:a", 0.0, dur)

	tween.chain().tween_callback(root.queue_free)


func _spawn_dust_puff(pos: Vector3, dir_x: float, intensity: float = 1.0) -> void:
	var host: Node = get_parent()
	if host == null:
		return

	var root := Node3D.new()
	host.add_child(root)
	root.global_position = Vector3(pos.x, maxf(0.06, pos.y + 0.06), 0.0)

	var tween := host.create_tween()
	tween.set_parallel(true)

	var count: int = 6 if intensity >= 1.1 else 4
	for i in range(count):
		var puff := MeshInstance3D.new()
		var p_mesh := SphereMesh.new()
		var r: float = randf_range(0.08, 0.15) * intensity
		p_mesh.radius = r
		p_mesh.height = r * 1.65
		p_mesh.radial_segments = 6
		p_mesh.rings = 4
		puff.mesh = p_mesh

		var p_mat := StandardMaterial3D.new()
		p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var tone: float = randf_range(0.76, 0.90)
		p_mat.albedo_color = Color(tone, tone * 0.91, tone * 0.76, 0.58)
		puff.material_override = p_mat
		root.add_child(puff)

		var spread_x: float = dir_x * randf_range(0.35, 0.95) * intensity if absf(dir_x) > 0.05 else randf_range(-0.65, 0.65) * intensity
		var target_pos := Vector3(spread_x, randf_range(0.14, 0.42) * intensity, randf_range(-0.28, 0.28))
		var dur: float = randf_range(0.20, 0.34)
		puff.scale = Vector3.ONE * 0.55
		tween.tween_property(puff, "position", target_pos, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(puff, "scale", Vector3.ONE * randf_range(1.35, 1.95), dur).set_ease(Tween.EASE_OUT)
		tween.tween_property(p_mat, "albedo_color:a", 0.0, dur)

	tween.chain().tween_callback(root.queue_free)


func _make_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


func _add_sphere(parent: Node3D, node_name: String, radius: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 14
	s.rings = 8
	m.mesh = s
	m.set_surface_override_material(0, mat)
	m.position = pos
	parent.add_child(m)
	_body_meshes.append(m)
	return m


func _add_sphere_fx(parent: Node3D, node_name: String, radius: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 14
	s.rings = 8
	m.mesh = s
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


func _add_cylinder(parent: Node3D, node_name: String, top_r: float, bot_r: float, h: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = 14
	m.mesh = c
	m.set_surface_override_material(0, mat)
	m.position = pos
	parent.add_child(m)
	_body_meshes.append(m)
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
