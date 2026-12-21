class_name FighterAI
extends Node

var fighter: ShaolinFighter = null
var target: ShaolinFighter = null
var difficulty: String = "normal"

# Difficulty-tuned parameters
var _block_chance: float = 0.45
var _jump_projectile_chance: float = 0.55
var _decision_interval_min: float = 0.14
var _decision_interval_max: float = 0.28
var _combo_follow_chance: float = 0.72
var _chi_wave_chance: float = 0.34
var _punish_chance: float = 0.65

# Runtime AI timers and state
var _decision_timer: float = 0.0
var _weave_dir: float = 0.0
var _weave_timer: float = 0.0

var _block_timer: float = 0.0
var _block_cooldown: float = 0.0
var _attack_cooldown: float = 0.0
var _special_cooldown: float = 0.0
var _jump_cooldown: float = 0.0

var _combo_step: int = 0
var _combo_timer: float = 0.0

var _was_target_attacking: bool = false
var _last_block_roll_for_attack: bool = false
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
			_block_chance = 0.25
			_jump_projectile_chance = 0.30
			_decision_interval_min = 0.24
			_decision_interval_max = 0.42
			_combo_follow_chance = 0.45
			_chi_wave_chance = 0.20
			_punish_chance = 0.35
		"hard":
			_block_chance = 0.65
			_jump_projectile_chance = 0.75
			_decision_interval_min = 0.08
			_decision_interval_max = 0.18
			_combo_follow_chance = 0.88
			_chi_wave_chance = 0.45
			_punish_chance = 0.85
		_:
			_block_chance = 0.45
			_jump_projectile_chance = 0.55
			_decision_interval_min = 0.14
			_decision_interval_max = 0.28
			_combo_follow_chance = 0.72
			_chi_wave_chance = 0.34
			_punish_chance = 0.65


func _reset_state() -> void:
	_decision_timer = _rng.randf_range(0.05, 0.2)
	_weave_dir = 0.0
	_weave_timer = 0.0
	_block_timer = 0.0
	_block_cooldown = 0.0
	_attack_cooldown = 0.0
	_special_cooldown = 0.0
	_jump_cooldown = 0.0
	_combo_step = 0
	_combo_timer = 0.0
	_was_target_attacking = false
	_last_block_roll_for_attack = false
	_pending_punish = false
	_punish_timer = 0.0


func _physics_process(delta: float) -> void:
	if fighter == null or target == null:
		return
	if not is_instance_valid(fighter) or not is_instance_valid(target):
		return
	if not fighter.is_ai:
		return

	if not fighter.can_act or fighter.is_ko():
		fighter.set_ai_input(0.0, false, false, false, false, false)
		return

	_tick_timers(delta)

	var dx: float = target.global_position.x - fighter.global_position.x
	var dist: float = absf(dx)
	var dir_to_target: float = 1.0 if dx >= 0.0 else -1.0

	var target_ko: bool = target.is_ko()
	if target_ko:
		fighter.set_ai_input(0.0, false, false, false, false, false)
		return

	var move_dir: float = 0.0
	var jump: bool = false
	var block: bool = false
	var light: bool = false
	var heavy: bool = false
	var special: bool = false

	var target_attacking: bool = _is_target_attacking()
	var incoming_projectile: bool = _detect_incoming_projectile()

	# Detect start and end of opponent attacks for reactive block & whiff punish
	if target_attacking and not _was_target_attacking:
		_last_block_roll_for_attack = true
		if dist <= 2.9 and _block_cooldown <= 0.0:
			if _rng.randf() < _block_chance:
				_block_timer = _rng.randf_range(0.28, 0.52)
				_block_cooldown = _rng.randf_range(0.55, 0.95)
	elif not target_attacking and _was_target_attacking:
		_last_block_roll_for_attack = false
		if dist <= 2.55 and _rng.randf() < _punish_chance:
			_pending_punish = true
			_punish_timer = 0.40
	_was_target_attacking = target_attacking

	# Priority 1: Jump over incoming projectile
	if incoming_projectile and _jump_cooldown <= 0.0:
		if _rng.randf() < _jump_projectile_chance:
			jump = true
			move_dir = dir_to_target
			_jump_cooldown = _rng.randf_range(0.75, 1.25)
			_block_timer = 0.0
		elif _block_cooldown <= 0.0:
			_block_timer = _rng.randf_range(0.26, 0.44)
			_block_cooldown = 0.60

	# Priority 2: Active guard block
	if _block_timer > 0.0 and not jump:
		block = true
		move_dir = 0.0
		fighter.set_ai_input(move_dir, jump, block, light, heavy, special)
		return

	# Priority 3: Continue an active 3-hit Light combo sequence
	if _combo_step > 0 and _combo_timer <= 0.0 and not jump:
		if dist <= 2.05:
			light = true
			_combo_step += 1
			if _combo_step >= 3:
				# End combo chain and occasionally finish with Heavy Chi Palm next
				_combo_step = 0
				_attack_cooldown = _rng.randf_range(0.45, 0.72)
			else:
				_combo_timer = _rng.randf_range(0.18, 0.27)
		else:
			_combo_step = 0

	# Priority 4: Punish a whiffed opponent attack
	elif _pending_punish and _attack_cooldown <= 0.0 and not jump:
		_pending_punish = false
		if dist <= 1.95:
			if _rng.randf() < 0.42:
				heavy = true
				_attack_cooldown = _rng.randf_range(0.55, 0.80)
			else:
				light = true
				if _rng.randf() < _combo_follow_chance:
					_combo_step = 1
					_combo_timer = _rng.randf_range(0.19, 0.26)
				_attack_cooldown = _rng.randf_range(0.40, 0.62)
		elif dist <= 2.85 and _get_fighter_chi() >= 40.0 and _special_cooldown <= 0.0:
			special = true
			_special_cooldown = _rng.randf_range(1.6, 2.5)
			_attack_cooldown = 0.65

	# Movement & footsies spacing
	if dist > 2.4:
		# Approach when far
		move_dir = dir_to_target
	elif dist >= 1.45:
		# Weave in/out at mid-range
		if _weave_timer <= 0.0:
			var roll: float = _rng.randf()
			if roll < 0.48:
				_weave_dir = dir_to_target
			elif roll < 0.78:
				_weave_dir = -dir_to_target
			else:
				_weave_dir = 0.0
			_weave_timer = _rng.randf_range(0.28, 0.58)
		move_dir = _weave_dir
	else:
		# Close-quarters: stay engaged or slight micro-step
		if _weave_timer <= 0.0:
			_weave_dir = -dir_to_target if _rng.randf() < 0.22 else 0.0
			_weave_timer = _rng.randf_range(0.18, 0.36)
		move_dir = _weave_dir

	# Periodic offensive decisions
	if _decision_timer <= 0.0 and not light and not heavy and not special and not jump:
		_decision_timer = _rng.randf_range(_decision_interval_min, _decision_interval_max)
		var chi_amount: float = _get_fighter_chi()

		# Mid/far range Chi Wave Special when chi >= 40
		if dist >= 2.25 and chi_amount >= 40.0 and _special_cooldown <= 0.0:
			if _rng.randf() < _chi_wave_chance:
				special = true
				move_dir = 0.0
				_special_cooldown = _rng.randf_range(1.8, 3.0)
				_attack_cooldown = 0.60

		# Close-range strikes
		elif dist <= 1.85 and _attack_cooldown <= 0.0:
			var atk_roll: float = _rng.randf()
			if atk_roll < 0.58:
				light = true
				if _rng.randf() < _combo_follow_chance:
					_combo_step = 1
					_combo_timer = _rng.randf_range(0.19, 0.27)
				_attack_cooldown = _rng.randf_range(0.42, 0.68)
			elif atk_roll < 0.86:
				heavy = true
				_attack_cooldown = _rng.randf_range(0.58, 0.88)
			elif chi_amount >= 40.0 and _special_cooldown <= 0.0:
				special = true
				_special_cooldown = _rng.randf_range(2.0, 3.2)
				_attack_cooldown = 0.65

		# Mid-range advancing Heavy Chi Palm poke
		elif dist <= 2.35 and _attack_cooldown <= 0.0 and _rng.randf() < 0.28:
			heavy = true
			move_dir = dir_to_target
			_attack_cooldown = _rng.randf_range(0.62, 0.92)

	fighter.set_ai_input(move_dir, jump, block, light, heavy, special)


func _tick_timers(delta: float) -> void:
	_decision_timer = maxf(0.0, _decision_timer - delta)
	_weave_timer = maxf(0.0, _weave_timer - delta)
	_block_timer = maxf(0.0, _block_timer - delta)
	_block_cooldown = maxf(0.0, _block_cooldown - delta)
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_special_cooldown = maxf(0.0, _special_cooldown - delta)
	_jump_cooldown = maxf(0.0, _jump_cooldown - delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)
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

			var delta_x: float = proj.global_position.x - self_pos.x
			var abs_dx: float = absf(delta_x)
			var abs_dy: float = absf(proj.global_position.y - (self_pos.y + 0.9))
			if abs_dx > 4.2 or abs_dx < 0.25 or abs_dy > 1.8:
				continue

			# Verify the projectile is moving toward this fighter if velocity/direction is exposed
			if "direction" in proj:
				var pdir: float = float(proj.get("direction"))
				if (delta_x > 0.0 and pdir < 0.0) or (delta_x < 0.0 and pdir > 0.0):
					return true
			elif "velocity" in proj:
				var pvel: Variant = proj.get("velocity")
				if pvel is Vector3:
					var vx: float = (pvel as Vector3).x
					if (delta_x > 0.0 and vx < -0.5) or (delta_x < 0.0 and vx > 0.5):
						return true
			else:
				return true

	return false
