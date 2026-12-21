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
const PS1_OVERLAY_SCRIPT_PATH := "res://scripts/fx/PS1Overlay.gd"

@onready var player1: ShaolinFighter = $Player1
@onready var player2: ShaolinFighter = $Player2
@onready var fight_camera: FightCamera = $FightCamera
@onready var fighter_ai: FighterAI = $FighterAI
@onready var fight_audio: FightAudio = $FightAudio
@onready var hud: FightHUD = $FightHUD

var ps1_overlay: Node = null
var _p1_weapon: String = "fists"
var _p2_weapon: String = "fists"
var _state: MatchState = MatchState.TITLE
var _vs_ai: bool = true
var _round_number: int = 1
var _p1_wins: int = 0
var _p2_wins: int = 0
var _round_timer: float = float(ROUND_TIME_SECONDS)
var _last_displayed_second: int = ROUND_TIME_SECONDS
var _round_seq: int = 0
var _last_chi: Dictionary = {1: 0.0, 2: 0.0}


func _ready() -> void:
	_setup_ps1_overlay()
	_configure_fighters(true)
	_connect_signals()
	fight_camera.set_targets(player1, player2)
	fighter_ai.setup(player2, player1, "normal")
	hud.set_names(P1_NAME, P2_NAME)
	hud.update_rounds(0, 0)
	hud.update_timer(ROUND_TIME_SECONDS)
	hud.set_weapon_display(1, _p1_weapon)
	hud.set_weapon_display(2, _p2_weapon)
	hud.set_camera_mode(_get_camera_mode_label())
	hud.set_ps1_enabled(_is_ps1_enabled())
	_reset_fighters_for_idle()
	hud.show_title_screen()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F2:
			_on_ps1_toggled()
		elif event.keycode == KEY_V:
			_on_camera_toggled()
		elif event.keycode == KEY_F11 or (event.alt_pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER)):
			_toggle_fullscreen()
		elif event.keycode == KEY_ESCAPE and _state != MatchState.TITLE:
			_on_menu_requested()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_START and _state != MatchState.TITLE:
			_on_menu_requested()


func _toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _setup_ps1_overlay() -> void:
	ps1_overlay = get_node_or_null("PS1Overlay")
	if ps1_overlay != null:
		return
	if not ResourceLoader.exists(PS1_OVERLAY_SCRIPT_PATH):
		return
	var script := load(PS1_OVERLAY_SCRIPT_PATH) as GDScript
	if script == null:
		return
	var node := CanvasLayer.new()
	node.name = "PS1Overlay"
	node.set_script(script)
	add_child(node)
	ps1_overlay = node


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

	player1.set("camera_ref", fight_camera)
	player2.set("camera_ref", fight_camera)
	player1.set("joy_device", 0)
	player2.set("joy_device", 1)

	if player1.has_method("set_weapon"):
		player1.call("set_weapon", _p1_weapon)
	if player2.has_method("set_weapon"):
		player2.call("set_weapon", _p2_weapon)


func _connect_signals() -> void:
	hud.mode_selected.connect(_on_mode_selected)
	hud.rematch_requested.connect(_on_rematch_requested)
	hud.menu_requested.connect(_on_menu_requested)
	hud.weapon_changed.connect(_on_weapon_changed)
	hud.ps1_toggled.connect(_on_ps1_toggled)
	hud.camera_toggled.connect(_on_camera_toggled)

	if fight_camera.has_signal("camera_mode_changed"):
		fight_camera.connect("camera_mode_changed", _on_camera_mode_changed)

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
	_last_chi[1] = 0.0
	_last_chi[2] = 0.0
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
	if player1.has_method("play_intro"):
		player1.play_intro()
	if player2.has_method("play_intro"):
		player2.play_intro()

	fight_audio.play_gong()
	var round_clip: String = "round_1"
	var round_subtext: String = "PREPARE FOR BATTLE"
	if _round_number == 1:
		round_clip = "round_1"
		round_subtext = "Show me your kung fu!"
		fight_audio.play_intro_quote(1)
	elif _round_number == 2:
		round_clip = "round_2"
	else:
		round_clip = "final_round"
		round_subtext = "FINAL ROUND"
	fight_audio.play_announcer(round_clip)
	hud.show_banner("ROUND %d" % _round_number, round_subtext, 1.25)
	await get_tree().create_timer(1.25).timeout
	if seq != _round_seq:
		return

	fight_audio.play_announcer("fight")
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

	var winner: ShaolinFighter = _get_fighter_by_id(winner_id)
	if winner != null and winner.has_method("play_victory"):
		winner.play_victory()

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
		if player1.has_method("play_victory"):
			player1.play_victory()
		fight_audio.play_gong()
		fight_audio.play_announcer("liang_wins")
		hud.show_match_end(P1_NAME)
		return
	if _p2_wins >= ROUNDS_TO_WIN:
		_state = MatchState.MATCH_END
		if player2.has_method("play_victory"):
			player2.play_victory()
		fight_audio.play_gong()
		fight_audio.play_announcer("shen_wins")
		hud.show_match_end(P2_NAME)
		return

	if winner_id != 0:
		_round_number += 1
	_begin_round(seq)


# --- Signal Handlers ---

func _on_mode_selected(vs_ai: bool) -> void:
	_start_match(vs_ai)


func _on_weapon_changed(player_id: int, weapon_id: String) -> void:
	if player_id == 1:
		_p1_weapon = weapon_id
		if player1.has_method("set_weapon"):
			player1.call("set_weapon", weapon_id)
	else:
		_p2_weapon = weapon_id
		if player2.has_method("set_weapon"):
			player2.call("set_weapon", weapon_id)
	hud.set_weapon_display(player_id, weapon_id)


func _on_ps1_toggled() -> void:
	if ps1_overlay == null:
		return
	var enabled: bool = false
	if ps1_overlay.has_method("toggle_ps1"):
		var result: Variant = ps1_overlay.call("toggle_ps1")
		if typeof(result) == TYPE_BOOL:
			enabled = result
		else:
			enabled = _is_ps1_enabled()
	hud.set_ps1_enabled(enabled)
	if _state == MatchState.FIGHTING:
		hud.show_banner("PS1 RETRO: %s" % ("ON" if enabled else "OFF"), "", 0.8)


func _on_camera_toggled() -> void:
	if fight_camera.has_method("toggle_camera_mode"):
		fight_camera.call("toggle_camera_mode")
	hud.set_camera_mode(_get_camera_mode_label())


func _on_camera_mode_changed(new_mode: Variant) -> void:
	var mode_str: String = _format_camera_mode(new_mode)
	hud.set_camera_mode(mode_str)
	if _state == MatchState.FIGHTING:
		hud.show_banner("CAM: %s" % mode_str, "", 0.8)


func _get_fighter_by_id(fighter_id: int) -> ShaolinFighter:
	if fighter_id == 1:
		return player1
	if fighter_id == 2:
		return player2
	return null


func _get_camera_mode_label() -> String:
	var mode_val: Variant = fight_camera.get("cam_mode")
	if mode_val != null:
		return _format_camera_mode(mode_val)
	var fallback_val: Variant = fight_camera.get("camera_mode")
	if fallback_val != null:
		return _format_camera_mode(fallback_val)
	return "3RD-PERSON"


func _format_camera_mode(mode_val: Variant) -> String:
	if typeof(mode_val) == TYPE_STRING:
		return str(mode_val).replace("_", "-").to_upper()
	if typeof(mode_val) == TYPE_INT:
		return "3RD-PERSON" if int(mode_val) == 0 else "SIDE-VIEW"
	return "3RD-PERSON"


func _is_ps1_enabled() -> bool:
	if ps1_overlay == null:
		return false
	var val: Variant = ps1_overlay.get("ps1_enabled")
	if typeof(val) == TYPE_BOOL:
		return val
	var enabled_val: Variant = ps1_overlay.get("enabled")
	if typeof(enabled_val) == TYPE_BOOL:
		return enabled_val
	return false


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
	var prev_chi: float = float(_last_chi.get(player_id, chi))
	_last_chi[player_id] = chi
	if _state == MatchState.FIGHTING and prev_chi - chi >= 20.0:
		fight_audio.play_chi_voice()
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
		fight_audio.play_kiai(true)
		fight_camera.add_shake(0.55)
		fight_camera.trigger_hitstop(0.065)
	else:
		fight_audio.play_hit(false)
		if combo >= 2:
			fight_audio.play_kiai(false)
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
	fight_audio.play_announcer("ko")
	fight_camera.add_shake(0.95)
	fight_camera.trigger_hitstop(0.14)

	var winner_id: int = 2 if loser_id == 1 else 1
	var winner: ShaolinFighter = _get_fighter_by_id(winner_id)
	if winner != null and winner.has_method("play_victory"):
		winner.play_victory()
	var seq: int = _round_seq
	hud.show_banner("K.O.!", _get_round_winner_subtext(winner_id), 1.8)
	await get_tree().create_timer(1.95).timeout
	if seq != _round_seq:
		return

	_finish_round(winner_id, seq)
