class_name FighterAI
extends Node

enum TacticalState {
	APPROACH,
	FOOTSIES_CIRCLE,
	PRESSURE_COMBO,
	DEFEND_GUARD,
	DISENGAGE_RESET,
	ANTI_AIR,
}

const MOVE_SMOOTH_RATE: float = 6.5
const STAGE_MIN_X: float = -7.0
const STAGE_MAX_X: float = 7.0
const STAGE_MIN_Z: float = -2.35
const STAGE_MAX_Z: float = 2.95

var fighter: ShaolinFighter = null
var target: ShaolinFighter = null
var difficulty: String = "normal"

# Tactical state machine
var _state: TacticalState = TacticalState.FOOTSIES_CIRCLE
var _state_timer: float = 0.0

# Smoothed analog movement outputs
var _cur_move: float = 0.0
var _cur_strafe: float = 0.0

# Difficulty-tuned parameters
var _block_chance: float = 0.42
var _dodge_chance: float = 0.28
var _jump_projectile_chance: float = 0.52
var _reaction_delay: float = 0.12
var _decision_interval_min: float = 0.16
var _decision_interval_max: float = 0.30
var _combo_follow_chance: float = 0.72
var _sweep_mixup_chance: float = 0.24
var _anti_air_chance: float = 0.48
var _chi_wave_chance: float = 0.32
var _punish_chance: float = 0.65
var _strafe_chance: float = 0.66

# Runtime AI timers and state
var _decision_timer: float = 0.0
var _stance_pause_timer: float = 0.0
var _in_stance_pause: bool = false
var _weave_dir: float = 0.0
var _weave_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 0.0

var _reaction_pending: bool = false
var _reaction_timer: float = 0.0
var _pending_guard_duration: float = 0.0

var _block_timer: float = 0.0
var _block_cooldown: float = 0.0
var _dodge_cooldown: float = 0.0
var _attack_cooldown: float = 0.0
var _special_cooldown: float = 0.0
var _jump_cooldown: float = 0.0
var _anti_air_cooldown: float = 0.0

var _combo_step: int = 0
var _combo_target_hits: int = 3
var _combo_timer: float = 0.0
var _combo_finish_heavy: bool = false

var _was_target_attacking: bool = false
var _was_target_airborne: bool = false
var _blocked_incoming_attack: bool = false
var _pending_punish: bool = false
var _punish_timer: float = 0.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func setup(self_fighter: ShaolinFighter, target_fighter: ShaolinFighter, difficulty: String = "normal") -> void:
	fighter = self_fighter
	target = target_fighter
	self.difficulty = difficulty.to_lower()
	_apply_difficulty(self.difficulty)
	_reset_state()


func _apply_difficulty(level: String) -> void:
	match level:
		"easy":
			_block_chance = 0.24
			_dodge_chance = 0.14
			_jump_projectile_chance = 0.30
			_reaction_delay = 0.19
			_decision_interval_min = 0.26
			_decision_interval_max = 0.44
			_combo_follow_chance = 0.45
			_sweep_mixup_chance = 0.12
			_anti_air_chance = 0.22
			_chi_wave_chance = 0.18
			_punish_chance = 0.34
			_strafe_chance = 0.44
		"hard":
			_block_chance = 0.62
			_dodge_chance = 0.42
			_jump_projectile_chance = 0.72
			_reaction_delay = 0.07
			_decision_interval_min = 0.10
			_decision_interval_max = 0.20
			_combo_follow_chance = 0.86
			_sweep_mixup_chance = 0.34
			_anti_air_chance = 0.72
			_chi_wave_chance = 0.44
			_punish_chance = 0.84
			_strafe_chance = 0.78
		_:
			_block_chance = 0.42
			_dodge_chance = 0.28
			_jump_projectile_chance = 0.52
			_reaction_delay = 0.12
			_decision_interval_min = 0.16
			_decision_interval_max = 0.30
			_combo_follow_chance = 0.72
			_sweep_mixup_chance = 0.24
			_anti_air_chance = 0.48
			_chi_wave_chance = 0.32
			_punish_chance = 0.65
			_strafe_chance = 0.66


func _reset_state() -> void:
	_state = TacticalState.FOOTSIES_CIRCLE
	_state_timer = _rng.randf_range(0.45, 0.90)
	_cur_move = 0.0
	_cur_strafe = 0.0
	_decision_timer = _rng.randf_range(0.08, 0.22)
	_stance_pause_timer = _rng.randf_range(0.60, 1.30)
	_in_stance_pause = false
	_weave_dir = 0.0
	_weave_timer = 0.0
	_strafe_dir = 1.0 if _rng.randf() < 0.5 else -1.0
	_strafe_timer = _rng.randf_range(0.55, 1.15)
	_reaction_pending = false
	_reaction_timer = 0.0
	_pending_guard_duration = 0.0
	_block_timer = 0.0
	_block_cooldown = 0.0
	_dodge_cooldown = 0.0
	_attack_cooldown = 0.0
	_special_cooldown = 0.0
	_jump_cooldown = 0.0
	_anti_air_cooldown = 0.0
	_combo_step = 0
	_combo_target_hits = 3
	_combo_timer = 0.0
	_combo_finish_heavy = false
	_was_target_attacking = false
	_was_target_airborne = false
	_blocked_incoming_attack = false
	_pending_punish = false
	_punish_timer = 0.0


func _get_preferred_range() -> float:
	if fighter == null:
		return 1.95
	match fighter.weapon_id:
		"fists":
			return 1.85
		"saber":
			return 2.15
		"staff":
			return 2.65
		"guandao":
			return 2.95
		_:
			return 1.95


func _physics_process(delta: float) -> void:
	if fighter == null or target == null:
		return
	if not is_instance_valid(fighter) or not is_instance_valid(target):
		return
	if not fighter.is_ai:
		return

	if not fighter.can_act or fighter.is_ko() or target.is_ko():
		_cur_move = move_toward(_cur_move, 0.0, MOVE_SMOOTH_RATE * delta)
		_cur_strafe = move_toward(_cur_strafe, 0.0, MOVE_SMOOTH_RATE * delta)
		fighter.set_ai_input(0.0, false, false, false, false, false, 0.0, false)
		return

	_tick_timers(delta)

	var dx: float = target.global_position.x - fighter.global_position.x
	var dz: float = target.global_position.z - fighter.global_position.z
	var dist: float = Vector2(dx, dz).length()
	var dir_to_target: float = 1.0 if dx >= 0.0 else -1.0
	var pref_range: float = _get_preferred_range()

	var target_move: float = 0.0
	var target_strafe: float = 0.0
	var jump: bool = false
	var block: bool = false
	var dodge: bool = false
	var light: bool = false
	var heavy: bool = false
	var special: bool = false
	var instant_strafe: bool = false

	var target_attacking: bool = _is_target_attacking()
	var target_airborne: bool = target.global_position.y > 0.65
	var incoming_projectile: bool = _detect_incoming_projectile()

	# ---------------------------------------------------------
	# Human-delayed reaction to opponent attack startup / whiff
	# ---------------------------------------------------------
	if target_attacking and not _was_target_attacking:
		if dist <= pref_range + 1.05:
			if _dodge_cooldown <= 0.0 and _rng.randf() < _dodge_chance * 0.72:
				_reaction_pending = false
				dodge = true
				_strafe_dir = _pick_safe_strafe_dir()
				_strafe_timer = _rng.randf_range(0.40, 0.75)
				target_strafe = _strafe_dir
				instant_strafe = true
				_dodge_cooldown = _rng.randf_range(1.15, 2.0)
				_block_timer = 0.0
			elif _block_cooldown <= 0.0 and _rng.randf() < _block_chance:
				_reaction_pending = true
				_reaction_timer = maxf(0.04, _reaction_delay + _rng.randf_range(-0.025, 0.04))
				_pending_guard_duration = _rng.randf_range(0.30, 0.56)
				_block_cooldown = _rng.randf_range(0.55, 0.98)
	elif not target_attacking and _was_target_attacking:
		_reaction_pending = false
		if _state == TacticalState.DEFEND_GUARD and _blocked_incoming_attack:
			_block_timer = minf(_block_timer, 0.06)
			_blocked_incoming_attack = false
			if dist <= pref_range + 0.65 and _rng.randf() < _punish_chance:
				_pending_punish = true
				_punish_timer = 0.42
		elif dist <= pref_range + 0.70 and _rng.randf() < _punish_chance * 0.85:
			_pending_punish = true
			_punish_timer = 0.40
	_was_target_attacking = target_attacking

	# Activate guard once human reaction delay elapses
	if _reaction_pending and _reaction_timer <= 0.0:
		_reaction_pending = false
		if target_attacking and dist <= pref_range + 1.15:
			_block_timer = _pending_guard_duration
			_blocked_incoming_attack = true
			_combo_step = 0
			_state = TacticalState.DEFEND_GUARD
			_state_timer = _block_timer

	# ---------------------------------------------------------
	# Priority 1: Anti-Air Dragon Uppercut vs close jumping foe
	# ---------------------------------------------------------
	if target_airborne and not _was_target_airborne and dist < 2.4 and _anti_air_cooldown <= 0.0:
		if _state != TacticalState.DEFEND_GUARD and _rng.randf() < _anti_air_chance:
			_state = TacticalState.ANTI_AIR
			_state_timer = 0.34
			_combo_step = 0
			_reaction_pending = false
			_anti_air_cooldown = _rng.randf_range(1.35, 2.35)
			block = true
			heavy = true
			target_move = 0.0
			target_strafe = 0.0
	_was_target_airborne = target_airborne

	# ---------------------------------------------------------
	# Priority 2: Evade incoming ChiProjectile (sidestep dodge or jump)
	# ---------------------------------------------------------
	if incoming_projectile and not dodge and not (block and heavy):
		if _dodge_cooldown <= 0.0 and _rng.randf() < 0.56:
			dodge = true
			_strafe_dir = _pick_safe_strafe_dir()
			_strafe_timer = _rng.randf_range(0.42, 0.75)
			target_strafe = _strafe_dir
			instant_strafe = true
			_dodge_cooldown = _rng.randf_range(1.0, 1.75)
			_block_timer = 0.0
			_reaction_pending = false
			_state = TacticalState.FOOTSIES_CIRCLE
			_state_timer = _rng.randf_range(0.45, 0.85)
		elif _jump_cooldown <= 0.0 and _rng.randf() < _jump_projectile_chance:
			jump = true
			target_move = dir_to_target * 0.85
			_jump_cooldown = _rng.randf_range(0.85, 1.35)
			_block_timer = 0.0
			_reaction_pending = false
			_state = TacticalState.APPROACH
			_state_timer = _rng.randf_range(0.45, 0.75)
		elif _block_cooldown <= 0.0:
			_block_timer = _rng.randf_range(0.28, 0.46)
			_block_cooldown = 0.65
			_state = TacticalState.DEFEND_GUARD
			_state_timer = _block_timer

	# ---------------------------------------------------------
	# Priority 3: Tactical State Machine
	# ---------------------------------------------------------
	if not dodge and not jump and not (block and heavy):
		match _state:
			TacticalState.DEFEND_GUARD:
				if _block_timer > 0.0:
					block = true
					target_move = 0.0
					target_strafe = 0.0
				else:
					# Finished guarding: punish if available, otherwise return to footsies
					if _pending_punish and dist <= pref_range + 0.55 and _attack_cooldown <= 0.0:
						_pending_punish = false
						_start_pressure_or_punish(dist, pref_range, true)
						if _rng.randf() < 0.36:
							heavy = true
							_combo_step = 0
							_attack_cooldown = _rng.randf_range(0.56, 0.82)
							_state = TacticalState.DISENGAGE_RESET
							_state_timer = _rng.randf_range(0.36, 0.60)
						else:
							light = true
							_combo_step = 1
							_combo_timer = _rng.randf_range(0.18, 0.25)
							_attack_cooldown = _rng.randf_range(0.42, 0.64)
					else:
						_state = TacticalState.FOOTSIES_CIRCLE
						_state_timer = _rng.randf_range(0.45, 0.90)

			TacticalState.ANTI_AIR:
				if _state_timer <= 0.0:
					_state = TacticalState.DISENGAGE_RESET
					_state_timer = _rng.randf_range(0.32, 0.55)
				else:
					target_move = 0.0
					target_strafe = 0.0

			TacticalState.PRESSURE_COMBO:
				if _combo_step > 0:
					if _combo_timer <= 0.0:
						if dist <= pref_range + 0.55:
							if _combo_step == 1 and _rng.randf() < _sweep_mixup_chance:
								# Mixup: Low Sweep (block + light)
								block = true
								light = true
								_combo_step = 0
								_attack_cooldown = _rng.randf_range(0.58, 0.86)
								_state = TacticalState.DISENGAGE_RESET
								_state_timer = _rng.randf_range(0.40, 0.68)
							elif _combo_step >= _combo_target_hits - 1 and _combo_finish_heavy:
								# Finisher: Heavy strike
								heavy = true
								_combo_step = 0
								_attack_cooldown = _rng.randf_range(0.60, 0.90)
								_state = TacticalState.DISENGAGE_RESET
								_state_timer = _rng.randf_range(0.42, 0.72)
							else:
								light = true
								_combo_step += 1
								if _combo_step >= _combo_target_hits:
									_combo_step = 0
									_attack_cooldown = _rng.randf_range(0.50, 0.78)
									_state = TacticalState.DISENGAGE_RESET
									_state_timer = _rng.randf_range(0.38, 0.66)
								else:
									_combo_timer = _rng.randf_range(0.18, 0.26)
						else:
							# Target slipped out of range — abort combo cleanly
							_combo_step = 0
							_state = TacticalState.FOOTSIES_CIRCLE
							_state_timer = _rng.randf_range(0.45, 0.85)
					else:
						# Brief composed forward micro-pressure between hits
						target_move = dir_to_target * 0.25 if dist > pref_range * 0.72 else 0.0
						target_strafe = 0.0
				else:
					if _state_timer <= 0.0:
						_state = TacticalState.DISENGAGE_RESET
						_state_timer = _rng.randf_range(0.38, 0.65)
					else:
						target_move = dir_to_target * 0.45 if dist > pref_range else 0.0
						target_strafe = _strafe_dir * 0.30

			TacticalState.DISENGAGE_RESET:
				var back_dir: float = -dir_to_target
				if _is_near_x_wall(back_dir):
					target_move = 0.0
					target_strafe = _pick_safe_strafe_dir()
				else:
					target_move = back_dir * 0.72
					target_strafe = _strafe_dir * 0.62
				if _state_timer <= 0.0 or dist > pref_range + 1.05:
					_state = TacticalState.FOOTSIES_CIRCLE
					_state_timer = _rng.randf_range(0.55, 1.15)
					_in_stance_pause = _rng.randf() < 0.45
					_stance_pause_timer = _rng.randf_range(0.25, 0.50)

			TacticalState.APPROACH:
				target_move = dir_to_target
				target_strafe = _strafe_dir * 0.42 if dist < pref_range + 2.4 else 0.0
				if dist <= pref_range + 0.35:
					_state = TacticalState.FOOTSIES_CIRCLE
					_state_timer = _rng.randf_range(0.55, 1.10)
				elif _decision_timer <= 0.0 and _special_cooldown <= 0.0:
					_decision_timer = _rng.randf_range(_decision_interval_min, _decision_interval_max)
					if dist >= maxf(2.45, pref_range + 0.65) and _get_fighter_chi() >= 40.0 and _rng.randf() < _chi_wave_chance:
						special = true
						target_move = 0.0
						target_strafe = 0.0
						_special_cooldown = _rng.randf_range(2.0, 3.2)
						_attack_cooldown = 0.65
						_state = TacticalState.FOOTSIES_CIRCLE
						_state_timer = _rng.randf_range(0.55, 0.95)

			TacticalState.FOOTSIES_CIRCLE:
				# Refresh lateral circle direction periodically
				if _strafe_timer <= 0.0:
					if _rng.randf() < _strafe_chance:
						_strafe_dir = _pick_safe_strafe_dir()
					else:
						_strafe_dir = 0.0
					_strafe_timer = _rng.randf_range(0.55, 1.25)

				# Natural brief martial-arts stance pauses (0.25s - 0.55s)
				if _stance_pause_timer <= 0.0:
					if _in_stance_pause:
						_in_stance_pause = false
						_stance_pause_timer = _rng.randf_range(0.65, 1.35)
					else:
						_in_stance_pause = _rng.randf() < 0.42
						_stance_pause_timer = _rng.randf_range(0.25, 0.55) if _in_stance_pause else _rng.randf_range(0.60, 1.15)

				if dist > pref_range + 0.85:
					_state = TacticalState.APPROACH
					_state_timer = _rng.randf_range(0.55, 1.05)
					target_move = dir_to_target
					target_strafe = _strafe_dir * 0.45
				elif _in_stance_pause:
					target_move = 0.0
					target_strafe = 0.0
				else:
					# Weave gently around weapon's optimal spacing band
					if _weave_timer <= 0.0:
						var min_band: float = maxf(1.25, pref_range - 0.42)
						var max_band: float = pref_range + 0.36
						if dist > max_band:
							_weave_dir = dir_to_target * 0.80
						elif dist < min_band:
							_weave_dir = -dir_to_target * 0.65 if not _is_near_x_wall(-dir_to_target) else 0.0
						else:
							var roll: float = _rng.randf()
							if roll < 0.38:
								_weave_dir = dir_to_target * 0.55
							elif roll < 0.66:
								_weave_dir = -dir_to_target * 0.50
							else:
								_weave_dir = 0.0
						_weave_timer = _rng.randf_range(0.32, 0.62)

					target_move = _weave_dir
					target_strafe = _strafe_dir * 0.88

				# Occasional proactive flank dodge at mid-range
				if _dodge_cooldown <= 0.0 and dist >= pref_range - 0.25 and dist <= pref_range + 1.45:
					if _rng.randf() < delta * (_dodge_chance * 0.42):
						dodge = true
						_strafe_dir = _pick_safe_strafe_dir()
						target_strafe = _strafe_dir
						instant_strafe = true
						_dodge_cooldown = _rng.randf_range(1.8, 3.0)

				# Whiff punish or composed offensive entry
				if not dodge and _pending_punish and _attack_cooldown <= 0.0:
					_pending_punish = false
					if dist <= pref_range + 0.50:
						_start_pressure_or_punish(dist, pref_range, true)
						if _rng.randf() < 0.38:
							heavy = true
							_combo_step = 0
							_attack_cooldown = _rng.randf_range(0.56, 0.82)
							_state = TacticalState.DISENGAGE_RESET
							_state_timer = _rng.randf_range(0.38, 0.62)
						else:
							light = true
							_combo_step = 1
							_combo_timer = _rng.randf_range(0.18, 0.26)
							_attack_cooldown = _rng.randf_range(0.42, 0.66)
					elif dist <= pref_range + 1.25 and _get_fighter_chi() >= 40.0 and _special_cooldown <= 0.0:
						special = true
						_special_cooldown = _rng.randf_range(1.8, 2.8)
						_attack_cooldown = 0.65

				elif not dodge and _decision_timer <= 0.0 and _attack_cooldown <= 0.0:
					_decision_timer = _rng.randf_range(_decision_interval_min, _decision_interval_max)
					var chi_amount: float = _get_fighter_chi()

					if dist <= pref_range + 0.12:
						var atk_roll: float = _rng.randf()
						if atk_roll < 0.54:
							_start_pressure_or_punish(dist, pref_range, false)
							light = true
							if _rng.randf() < _combo_follow_chance:
								_combo_step = 1
								_combo_timer = _rng.randf_range(0.18, 0.26)
							else:
								_combo_step = 0
								_state = TacticalState.DISENGAGE_RESET
								_state_timer = _rng.randf_range(0.34, 0.58)
							_attack_cooldown = _rng.randf_range(0.45, 0.72)
						elif atk_roll < 0.70:
							# Low Sweep mixup entry
							block = true
							light = true
							_attack_cooldown = _rng.randf_range(0.58, 0.88)
							_state = TacticalState.DISENGAGE_RESET
							_state_timer = _rng.randf_range(0.38, 0.64)
						elif atk_roll < 0.90:
							heavy = true
							_attack_cooldown = _rng.randf_range(0.60, 0.92)
							_state = TacticalState.DISENGAGE_RESET
							_state_timer = _rng.randf_range(0.40, 0.66)
						elif chi_amount >= 40.0 and _special_cooldown <= 0.0:
							special = true
							_special_cooldown = _rng.randf_range(2.1, 3.3)
							_attack_cooldown = 0.68
					elif dist <= pref_range + 0.65:
						# Advancing weapon poke
						if _rng.randf() < 0.30:
							heavy = true
							target_move = dir_to_target * 0.85
							_attack_cooldown = _rng.randf_range(0.64, 0.96)
							_state = TacticalState.DISENGAGE_RESET
							_state_timer = _rng.randf_range(0.36, 0.62)
						elif chi_amount >= 40.0 and _special_cooldown <= 0.0 and _rng.randf() < _chi_wave_chance * 0.65:
							special = true
							_special_cooldown = _rng.randf_range(2.0, 3.2)
							_attack_cooldown = 0.65

	# Smooth analog interpolation — eliminates robotic snapping/twitching
	_cur_move = move_toward(_cur_move, target_move, MOVE_SMOOTH_RATE * delta)
	if instant_strafe:
		_cur_strafe = target_strafe
	else:
		_cur_strafe = move_toward(_cur_strafe, target_strafe, MOVE_SMOOTH_RATE * delta)

	# Keep dodge rolls crisp in the intended lateral direction
	var send_move: float = _cur_move
	var send_strafe: float = _cur_strafe
	if block and (light or heavy):
		send_move = 0.0
		send_strafe = 0.0
	elif block and not light and not heavy:
		send_move = 0.0
		send_strafe = 0.0
	elif special:
		send_move = 0.0
		send_strafe = 0.0

	fighter.set_ai_input(send_move, jump, block, light, heavy, special, send_strafe, dodge)


func _start_pressure_or_punish(_dist: float, _pref_range: float, is_punish: bool) -> void:
	_state = TacticalState.PRESSURE_COMBO
	_combo_target_hits = 2 if _rng.randf() < 0.45 else 3
	if is_punish and _rng.randf() < 0.55:
		_combo_target_hits = 3
	_combo_finish_heavy = _rng.randf() < 0.45
	_state_timer = _rng.randf_range(0.65, 1.05)


func _pick_safe_strafe_dir() -> float:
	if fighter == null:
		return 1.0 if _rng.randf() < 0.5 else -1.0
	var z: float = fighter.global_position.z
	if z <= STAGE_MIN_Z + 0.35:
		return 1.0
	if z >= STAGE_MAX_Z - 0.35:
		return -1.0
	return 1.0 if _rng.randf() < 0.5 else -1.0


func _is_near_x_wall(dir_x: float) -> bool:
	if fighter == null:
		return false
	var x: float = fighter.global_position.x
	if dir_x < -0.1 and x <= STAGE_MIN_X + 0.6:
		return true
	if dir_x > 0.1 and x >= STAGE_MAX_X - 0.6:
		return true
	return false


func _tick_timers(delta: float) -> void:
	_state_timer = maxf(0.0, _state_timer - delta)
	_decision_timer = maxf(0.0, _decision_timer - delta)
	_stance_pause_timer = maxf(0.0, _stance_pause_timer - delta)
	_weave_timer = maxf(0.0, _weave_timer - delta)
	_strafe_timer = maxf(0.0, _strafe_timer - delta)
	_block_timer = maxf(0.0, _block_timer - delta)
	_block_cooldown = maxf(0.0, _block_cooldown - delta)
	_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_special_cooldown = maxf(0.0, _special_cooldown - delta)
	_jump_cooldown = maxf(0.0, _jump_cooldown - delta)
	_anti_air_cooldown = maxf(0.0, _anti_air_cooldown - delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)
	if _reaction_pending:
		_reaction_timer = maxf(0.0, _reaction_timer - delta)
	if _pending_punish:
		_punish_timer -= delta
		if _punish_timer <= 0.0:
			_pending_punish = false


func _get_fighter_chi() -> float:
	if "chi" in fighter:
		return float(fighter.get("chi"))
	return 0.0


func _is_target_attacking() -> bool:
	if target.has_method("is_attacking"):
		return bool(target.call("is_attacking"))
	if "is_attacking" in target:
		return bool(target.get("is_attacking"))
	if "attack_timer" in target and float(target.get("attack_timer")) > 0.0:
		return true
	if "state" in target:
		var state_val: Variant = target.get("state")
		var s: String = str(state_val).to_upper()
		if s.contains("ATTACK") or s.contains("LIGHT") or s.contains("HEAVY") or s.contains("SPECIAL"):
			return true
	return false


func _detect_incoming_projectile() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null:
		return false

	var groups: Array[String] = ["projectiles", "chi_waves", "chi_projectiles"]
	var self_pos: Vector3 = fighter.global_position

	for group_name in groups:
		for node in tree.get_nodes_in_group(group_name):
			if not (node is Node3D) or not is_instance_valid(node):
				continue
			var proj := node as Node3D
			if "owner_fighter" in proj and proj.get("owner_fighter") == fighter:
				continue
			if "sender" in proj and proj.get("sender") == fighter:
				continue

			var delta_xz := Vector2(proj.global_position.x - self_pos.x, proj.global_position.z - self_pos.z)
			var dist_xz: float = delta_xz.length()
			var abs_dy: float = absf(proj.global_position.y - (self_pos.y + 0.9))
			if dist_xz > 4.4 or dist_xz < 0.25 or abs_dy > 1.8:
				continue

			# Verify the projectile is moving toward this fighter in 3D XZ plane
			if "velocity" in proj:
				var pvel: Variant = proj.get("velocity")
				if pvel is Vector3:
					var pv := pvel as Vector3
					var vel_xz := Vector2(pv.x, pv.z)
					if vel_xz.length() > 0.5 and delta_xz.dot(vel_xz) < -0.1:
						return true
					continue
			if "direction" in proj:
				var pdir_val: Variant = proj.get("direction")
				if pdir_val is Vector3:
					var dv := pdir_val as Vector3
					var dir_xz := Vector2(dv.x, dv.z)
					if dir_xz.length() > 0.05 and delta_xz.dot(dir_xz) < -0.05:
						return true
				else:
					var pdir: float = float(pdir_val)
					if (delta_xz.x > 0.0 and pdir < 0.0) or (delta_xz.x < 0.0 and pdir > 0.0):
						return true
			else:
				return true

	return false
