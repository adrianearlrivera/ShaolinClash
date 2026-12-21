extends Node3D

enum MatchState {
	TITLE,
	ROUND_INTRO,
	FIGHTING,
	ROUND_END,
	MATCH_END,
}

const P1_NAME := "Master Liang"
const P2_NAME := "Master Shen"
const P1_SPAWN := Vector3(-2.6, 0.0, 0.0)
const P2_SPAWN := Vector3(2.6, 0.0, 0.0)
const ROUND_TIME_SECONDS := 99
const ROUNDS_TO_WIN := 2

@onready var player1: ShaolinFighter = $Player1
@onready var player2: ShaolinFighter = $Player2
@onready var fight_camera: FightCamera = $FightCamera
@onready var fighter_ai: FighterAI = $FighterAI
@onready var fight_audio: FightAudio = $FightAudio
@onready var hud: FightHUD = $FightHUD

var _state: MatchState = MatchState.TITLE
var _vs_ai: bool = true
var _round_number: int = 1
var _p1_wins: int = 0
var _p2_wins: int = 0
var _round_timer: float = float(ROUND_TIME_SECONDS)
var _last_displayed_second: int = ROUND_TIME_SECONDS
var _round_seq: int = 0


func _ready() -> void:
	_configure_fighters(true)
	_connect_signals()
	fight_camera.set_targets(player1, player2)
	fighter_ai.setup(player2, player1, "normal")
	hud.set_names(P1_NAME, P2_NAME)
	hud.update_rounds(0, 0)
	hud.update_timer(ROUND_TIME_SECONDS)
	_reset_fighters_for_idle()
	hud.show_title_screen()


func _process(delta: float) -> void:
	if _state != MatchState.FIGHTING:
		return

	_round_timer = maxf(0.0, _round_timer - delta)
	var whole_sec: int = ceili(_round_timer)
	if whole_sec != _last_displayed_second:
		_last_displayed_second = whole_sec
		hud.update_timer(whole_sec)

	if _round_timer <= 0.0:
		_handle_time_over()


func _configure_fighters(vs_ai: bool) -> void:
	_vs_ai = vs_ai

	player1.player_id = 1
	player1.fighter_name = P1_NAME
	player1.robe_color = Color(0.95, 0.56, 0.08)
	player1.sash_color = Color(0.75, 0.14, 0.12)
	player1.chi_color = Color(1.0, 0.80, 0.22)
	player1.is_ai = false

	player2.player_id = 2
	player2.fighter_name = P2_NAME
	player2.robe_color = Color(0.72, 0.11, 0.13)
	player2.sash_color = Color(0.14, 0.12, 0.16)
	player2.chi_color = Color(0.28, 0.78, 1.0)
	player2.is_ai = vs_ai

	player1.opponent = player2
	player2.opponent = player1


func _connect_signals() -> void:
	hud.mode_selected.connect(_on_mode_selected)
	hud.rematch_requested.connect(_on_rematch_requested)
	hud.menu_requested.connect(_on_menu_requested)

	for fighter in [player1, player2]:
		fighter.health_changed.connect(_on_fighter_health_changed)
		fighter.chi_changed.connect(_on_fighter_chi_changed)
		fighter.hit_landed.connect(_on_fighter_hit_landed)
		fighter.ko_occurred.connect(_on_fighter_ko)


func _reset_fighters_for_idle() -> void:
	_clear_projectiles()
	player1.reset_for_round(P1_SPAWN, 1)
	player2.reset_for_round(P2_SPAWN, -1)
	player1.can_act = false
	player2.can_act = false
	fight_camera.set_targets(player1, player2)


func _clear_projectiles() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for group_name in ["projectiles", "chi_waves", "chi_projectiles"]:
		for node in tree.get_nodes_in_group(group_name):
			if is_instance_valid(node):
				node.queue_free()


func _start_match(vs_ai: bool) -> void:
	_round_seq += 1
	_configure_fighters(vs_ai)
	fighter_ai.setup(player2, player1, "normal")

	_round_number = 1
	_p1_wins = 0
	_p2_wins = 0
	hud.set_names(P1_NAME, P2_NAME)
	hud.update_rounds(_p1_wins, _p2_wins)
	hud.hide_title_screen()
	_begin_round(_round_seq)


func _begin_round(seq: int) -> void:
	if seq != _round_seq:
		return

	_state = MatchState.ROUND_INTRO
	_round_timer = float(ROUND_TIME_SECONDS)
	_last_displayed_second = ROUND_TIME_SECONDS
	hud.update_timer(ROUND_TIME_SECONDS)
	_reset_fighters_for_idle()

	fight_audio.play_gong()
	hud.show_banner("ROUND %d" % _round_number, "PREPARE FOR BATTLE", 1.25)
	await get_tree().create_timer(1.25).timeout
	if seq != _round_seq:
		return

	hud.show_banner("FIGHT!", "", 0.85)
	fight_camera.add_shake(0.18)
	player1.can_act = true
	player2.can_act = true
	_state = MatchState.FIGHTING


func _handle_time_over() -> void:
	if _state != MatchState.FIGHTING:
		return
	_state = MatchState.ROUND_END
	player1.can_act = false
	player2.can_act = false
	fight_audio.play_gong()

	var winner_id: int = 0
	if player1.health > player2.health:
		winner_id = 1
	elif player2.health > player1.health:
		winner_id = 2

	var seq: int = _round_seq
	hud.show_banner("TIME OVER!", _get_round_winner_subtext(winner_id), 1.6)
	await get_tree().create_timer(1.7).timeout
	if seq != _round_seq:
		return

	_finish_round(winner_id, seq)


func _get_round_winner_subtext(winner_id: int) -> String:
	if winner_id == 1:
		return "%s TAKES THE ROUND" % P1_NAME.to_upper()
	if winner_id == 2:
		return "%s TAKES THE ROUND" % P2_NAME.to_upper()
	return "DRAW — REPLAY ROUND"


func _finish_round(winner_id: int, seq: int) -> void:
	if seq != _round_seq:
		return

	if winner_id == 1:
		_p1_wins += 1
	elif winner_id == 2:
		_p2_wins += 1

	hud.update_rounds(_p1_wins, _p2_wins)

	if _p1_wins >= ROUNDS_TO_WIN:
		_state = MatchState.MATCH_END
		fight_audio.play_gong()
		hud.show_match_end(P1_NAME)
		return
	if _p2_wins >= ROUNDS_TO_WIN:
		_state = MatchState.MATCH_END
		fight_audio.play_gong()
		hud.show_match_end(P2_NAME)
		return

	if winner_id != 0:
		_round_number += 1
	_begin_round(seq)


# --- Signal Handlers ---

func _on_mode_selected(vs_ai: bool) -> void:
	_start_match(vs_ai)


func _on_rematch_requested() -> void:
	_start_match(_vs_ai)


func _on_menu_requested() -> void:
	_round_seq += 1
	_state = MatchState.TITLE
	_p1_wins = 0
	_p2_wins = 0
	_round_number = 1
	hud.update_rounds(0, 0)
	hud.update_timer(ROUND_TIME_SECONDS)
	_reset_fighters_for_idle()
	hud.show_title_screen()


func _on_fighter_health_changed(player_id: int, hp: float, max_hp: float) -> void:
	hud.update_health(player_id, hp, max_hp)


func _on_fighter_chi_changed(player_id: int, chi: float, max_chi: float) -> void:
	hud.update_chi(player_id, chi, max_chi)


func _on_fighter_hit_landed(
	attacker_id: int,
	_defender_id: int,
	_damage: float,
	blocked: bool,
	heavy: bool,
	_hit_pos: Vector3,
	combo: int
) -> void:
	if blocked:
		fight_audio.play_block()
		fight_camera.add_shake(0.16)
		return

	if heavy:
		fight_audio.play_hit(true)
		fight_camera.add_shake(0.55)
		fight_camera.trigger_hitstop(0.065)
	else:
		fight_audio.play_hit(false)
		fight_camera.add_shake(0.26)
		fight_camera.trigger_hitstop(0.035)

	if combo >= 2:
		hud.show_combo(attacker_id, combo)


func _on_fighter_ko(loser_id: int) -> void:
	if _state != MatchState.FIGHTING:
		return

	_state = MatchState.ROUND_END
	player1.can_act = false
	player2.can_act = false

	fight_audio.play_ko()
	fight_camera.add_shake(0.95)
	fight_camera.trigger_hitstop(0.14)

	var winner_id: int = 2 if loser_id == 1 else 1
	var seq: int = _round_seq
	hud.show_banner("K.O.!", _get_round_winner_subtext(winner_id), 1.8)
	await get_tree().create_timer(1.95).timeout
	if seq != _round_seq:
		return

	_finish_round(winner_id, seq)
