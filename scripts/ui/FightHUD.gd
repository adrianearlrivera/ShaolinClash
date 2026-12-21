class_name FightHUD
extends CanvasLayer

signal mode_selected(vs_ai: bool)
signal rematch_requested()
signal menu_requested()
signal weapon_changed(player_id: int, weapon_id: String)
signal ps1_toggled()
signal camera_toggled()

const WEAPON_OPTIONS: Array[Dictionary] = [
	{"id": "fists", "label": "Iron Fist", "tag": "SPD +++ · RCH + · PWR ++"},
	{"id": "staff", "label": "Bo Staff", "tag": "SPD ++ · RCH +++ · PWR ++"},
	{"id": "saber", "label": "Twin Dao", "tag": "SPD +++ · RCH ++ · PWR ++"},
	{"id": "guandao", "label": "Guan Dao", "tag": "SPD + · RCH +++ · PWR +++"},
]

# --- Palette (Classic PS1 Martial Arts Arcade) ---
const COLOR_LACQUER := Color(0.05, 0.03, 0.02, 0.90)
const COLOR_LACQUER_SOFT := Color(0.09, 0.06, 0.04, 0.82)
const COLOR_GOLD := Color(0.95, 0.76, 0.28, 1.0)
const COLOR_GOLD_DIM := Color(0.55, 0.42, 0.16, 0.92)
const COLOR_GOLD_BRIGHT := Color(1.0, 0.92, 0.52, 1.0)
const COLOR_FOCUS_GOLD := Color("#facc15")
const COLOR_IVORY := Color(0.98, 0.94, 0.85, 1.0)
const COLOR_MUTED := Color(0.78, 0.72, 0.62, 1.0)
const COLOR_P1_HP := Color(0.18, 0.88, 0.24, 1.0)
const COLOR_P1_HP_MID := Color(0.98, 0.78, 0.10, 1.0)
const COLOR_P1_HP_LOW := Color(0.96, 0.16, 0.14, 1.0)
const COLOR_P2_HP := Color(0.18, 0.88, 0.24, 1.0)
const COLOR_P2_HP_MID := Color(0.98, 0.78, 0.10, 1.0)
const COLOR_P2_HP_LOW := Color(0.96, 0.16, 0.14, 1.0)
const COLOR_P1_ACCENT := Color(0.96, 0.64, 0.08, 1.0)
const COLOR_P2_ACCENT := Color(0.84, 0.17, 0.19, 1.0)
const COLOR_DAMAGE_TRAIL := Color(1.0, 0.92, 0.68, 0.95)
const COLOR_CHI_GOLD := Color(0.96, 0.72, 0.14, 1.0)
const COLOR_CHI_FULL := Color(1.0, 0.95, 0.45, 1.0)
const COLOR_PIP_OFF := Color(0.14, 0.11, 0.08, 0.92)
const COLOR_STAR_OFF := Color(0.42, 0.34, 0.20, 0.85)
const COLOR_CRIMSON := Color(0.68, 0.12, 0.12, 1.0)
const COLOR_SAFFRON := Color(0.85, 0.52, 0.08, 1.0)

# --- Controller Navigation Constants ---
const JOY_DEVICE := 0
const STICK_DEADZONE := 0.55
const TRIGGER_DEADZONE := 0.55
const NAV_REPEAT_COOLDOWN := 0.2
const MENU_INPUT_LOCKOUT := 0.15
const FOCUS_SCALE := Vector2(1.06, 1.06)

# --- HUD nodes ---
var _root: Control
var _combat_hud: Control

var _p1_name_label: Label
var _p2_name_label: Label
var _p1_hp_bar: ProgressBar
var _p2_hp_bar: ProgressBar
var _p1_hp_trail: ProgressBar
var _p2_hp_trail: ProgressBar
var _p1_hp_fill: StyleBoxFlat
var _p2_hp_fill: StyleBoxFlat
var _p1_chi_bar: ProgressBar
var _p2_chi_bar: ProgressBar
var _p1_chi_fill: StyleBoxFlat
var _p2_chi_fill: StyleBoxFlat
var _p1_chi_ready_label: Label
var _p2_chi_ready_label: Label
var _p1_pips: Array[Panel] = []
var _p2_pips: Array[Panel] = []

var _timer_label: Label
var _timer_panel: PanelContainer

var _banner_container: CenterContainer
var _banner_panel: PanelContainer
var _banner_label: Label
var _banner_sub_label: Label
var _banner_tween: Tween

var _p1_combo_container: VBoxContainer
var _p1_combo_num_label: Label
var _p1_combo_text_label: Label
var _p1_combo_tween: Tween

var _p2_combo_container: VBoxContainer
var _p2_combo_num_label: Label
var _p2_combo_text_label: Label
var _p2_combo_tween: Tween

var _p1_trail_tween: Tween
var _p2_trail_tween: Tween

var _title_overlay: Control
var _match_end_overlay: Control
var _winner_label: Label
var _winner_sub_label: Label

# --- Loadout / Camera / PS1 HUD state ---
var _p1_weapon_id: String = "fists"
var _p2_weapon_id: String = "fists"
var _p1_weapon_buttons: Dictionary = {}
var _p2_weapon_buttons: Dictionary = {}
var _p1_weapon_tag_label: Label
var _p2_weapon_tag_label: Label
var _camera_mode_text: String = "3RD-PERSON"
var _ps1_enabled: bool = false
var _status_pill_label: Label
var _status_weapons_label: Label

# --- Menu Focus & PS5 DualSense Navigation State ---
var _title_rows: Array[Array] = []
var _title_row: int = 0
var _title_col: int = 0
var _end_buttons: Array[Button] = []
var _end_idx: int = 0
var _button_base_colors: Dictionary = {}
var _button_scale_tweens: Dictionary = {}
var _nav_cooldown: float = 0.0
var _nav_last_dir: Vector2i = Vector2i.ZERO
var _menu_lockout: float = 0.0
var _prev_cross_down: bool = false
var _prev_circle_down: bool = false
var _prev_l1_down: bool = false
var _prev_r1_down: bool = false
var _prev_l2_down: bool = false
var _prev_r2_down: bool = false


func _ready() -> void:
	layer = 10
	_build_ui()
	update_rounds(0, 0)
	update_health(1, 100.0, 100.0)
	update_health(2, 100.0, 100.0)
	update_chi(1, 0.0, 100.0)
	update_chi(2, 0.0, 100.0)
	update_timer(99)
	show_title_screen()


func _process(delta: float) -> void:
	if _menu_lockout > 0.0:
		_menu_lockout = maxf(_menu_lockout - delta, 0.0)

	var in_title: bool = _is_title_active()
	var in_end: bool = _is_match_end_active()
	if not in_title and not in_end:
		_reset_joy_edge_state()
		return

	if _nav_cooldown > 0.0:
		_nav_cooldown = maxf(_nav_cooldown - delta, 0.0)

	if not Input.get_connected_joypads().has(JOY_DEVICE):
		_reset_joy_edge_state()
		return

	# Poll D-Pad + Left Stick directional navigation with cooldown
	var nav_dir: Vector2i = _read_joy_direction()
	if nav_dir != Vector2i.ZERO:
		if nav_dir != _nav_last_dir or _nav_cooldown <= 0.0:
			navigate_menu(nav_dir.x, nav_dir.y)
			_nav_last_dir = nav_dir
			_nav_cooldown = NAV_REPEAT_COOLDOWN
	else:
		_nav_last_dir = Vector2i.ZERO
		_nav_cooldown = 0.0

	# Edge-triggered DualSense face & shoulder buttons
	var cross_down: bool = Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_A)
	var circle_down: bool = Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_B)
	var l1_down: bool = Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_LEFT_SHOULDER)
	var r1_down: bool = Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_RIGHT_SHOULDER)
	var l2_down: bool = Input.get_joy_axis(JOY_DEVICE, JOY_AXIS_TRIGGER_LEFT) > TRIGGER_DEADZONE
	var r2_down: bool = Input.get_joy_axis(JOY_DEVICE, JOY_AXIS_TRIGGER_RIGHT) > TRIGGER_DEADZONE

	if _menu_lockout <= 0.0:
		if cross_down and not _prev_cross_down:
			_activate_focused_button()
		elif circle_down and not _prev_circle_down and in_end:
			_trigger_match_end_menu()
		elif in_title:
			if l1_down and not _prev_l1_down:
				_cycle_weapon(1, -1)
			if r1_down and not _prev_r1_down:
				_cycle_weapon(1, 1)
			if l2_down and not _prev_l2_down:
				_cycle_weapon(2, -1)
			if r2_down and not _prev_r2_down:
				_cycle_weapon(2, 1)

	_prev_cross_down = cross_down
	_prev_circle_down = circle_down
	_prev_l1_down = l1_down
	_prev_r1_down = r1_down
	_prev_l2_down = l2_down
	_prev_r2_down = r2_down


func _unhandled_input(event: InputEvent) -> void:
	var in_title: bool = _is_title_active()
	var in_end: bool = _is_match_end_active()
	if not in_title and not in_end:
		return

	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		var handled: bool = true
		match key_ev.keycode:
			KEY_LEFT, KEY_A:
				navigate_menu(-1, 0)
			KEY_RIGHT, KEY_D:
				navigate_menu(1, 0)
			KEY_UP, KEY_W:
				navigate_menu(0, -1)
			KEY_DOWN, KEY_S:
				navigate_menu(0, 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _menu_lockout <= 0.0:
					_activate_focused_button()
			KEY_ESCAPE:
				if in_end and _menu_lockout <= 0.0:
					_trigger_match_end_menu()
				else:
					handled = false
			_:
				handled = false
		if handled and get_viewport():
			get_viewport().set_input_as_handled()


# --- Public API ---

func get_focused_menu_index() -> int:
	if _is_match_end_active():
		return _end_idx
	var flat_idx: int = 0
	for r in range(_title_rows.size()):
		if r == _title_row:
			return flat_idx + clampi(_title_col, 0, maxi(_title_rows[r].size() - 1, 0))
		flat_idx += _title_rows[r].size()
	return 0


func navigate_menu(dx: int, dy: int) -> void:
	if _is_match_end_active():
		if _end_buttons.is_empty():
			return
		var step: int = dx if dx != 0 else dy
		if step != 0:
			_end_idx = posmod(_end_idx + step, _end_buttons.size())
		_refresh_match_end_focus()
		return

	if _title_rows.is_empty():
		return
	if dy != 0:
		_title_row = posmod(_title_row + dy, _title_rows.size())
		var new_row_size: int = _title_rows[_title_row].size()
		_title_col = clampi(_title_col, 0, maxi(new_row_size - 1, 0))
	if dx != 0:
		var cur_row_size: int = _title_rows[_title_row].size()
		if cur_row_size > 0:
			_title_col = posmod(_title_col + dx, cur_row_size)
	_refresh_title_focus()


func show_title_screen() -> void:
	if not _title_overlay:
		return
	_title_overlay.visible = true
	_title_overlay.modulate = Color.WHITE
	if _match_end_overlay:
		_match_end_overlay.visible = false
	if _combat_hud:
		_combat_hud.visible = false
	if _banner_container:
		_banner_container.visible = false
	_hide_combos()
	_title_row = 0
	_title_col = 0
	_nav_cooldown = 0.0
	_nav_last_dir = Vector2i.ZERO
	_menu_lockout = MENU_INPUT_LOCKOUT
	_sync_joy_edge_state()
	_refresh_title_focus()


func hide_title_screen() -> void:
	if not _title_overlay:
		return
	_title_overlay.visible = false
	if _match_end_overlay:
		_match_end_overlay.visible = false
	if _combat_hud:
		_combat_hud.visible = true


func set_names(p1_name: String, p2_name: String) -> void:
	if _p1_name_label:
		_p1_name_label.text = p1_name.to_upper()
	if _p2_name_label:
		_p2_name_label.text = p2_name.to_upper()


func update_health(player_id: int, hp: float, max_hp: float) -> void:
	var safe_max: float = maxf(max_hp, 1.0)
	var ratio: float = clampf(hp / safe_max, 0.0, 1.0) * 100.0
	var hp_color: Color = _get_health_bar_color(ratio / 100.0)

	if player_id == 1:
		if not _p1_hp_bar:
			return
		var prev_val: float = _p1_hp_trail.value
		_p1_hp_bar.value = ratio
		_p1_hp_fill.bg_color = hp_color
		if ratio >= prev_val:
			_p1_hp_trail.value = ratio
		else:
			if _p1_trail_tween and _p1_trail_tween.is_valid():
				_p1_trail_tween.kill()
			_p1_trail_tween = create_tween()
			_p1_trail_tween.tween_interval(0.18)
			_p1_trail_tween.tween_property(_p1_hp_trail, "value", ratio, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		if not _p2_hp_bar:
			return
		var prev_val2: float = _p2_hp_trail.value
		_p2_hp_bar.value = ratio
		_p2_hp_fill.bg_color = hp_color
		if ratio >= prev_val2:
			_p2_hp_trail.value = ratio
		else:
			if _p2_trail_tween and _p2_trail_tween.is_valid():
				_p2_trail_tween.kill()
			_p2_trail_tween = create_tween()
			_p2_trail_tween.tween_interval(0.18)
			_p2_trail_tween.tween_property(_p2_hp_trail, "value", ratio, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func update_chi(player_id: int, chi: float, max_chi: float) -> void:
	var safe_max: float = maxf(max_chi, 1.0)
	var ratio: float = clampf(chi / safe_max, 0.0, 1.0) * 100.0
	var is_full: bool = ratio >= 99.5

	if player_id == 1:
		if not _p1_chi_bar:
			return
		_p1_chi_bar.value = ratio
		_p1_chi_fill.bg_color = COLOR_CHI_FULL if is_full else COLOR_CHI_GOLD
		_p1_chi_ready_label.visible = is_full
	else:
		if not _p2_chi_bar:
			return
		_p2_chi_bar.value = ratio
		_p2_chi_fill.bg_color = COLOR_CHI_FULL if is_full else COLOR_CHI_GOLD
		_p2_chi_ready_label.visible = is_full


func update_timer(seconds: int) -> void:
	if not _timer_label:
		return
	var clamped: int = maxi(seconds, 0)
	_timer_label.text = "%02d" % clamped
	if clamped <= 15:
		_timer_label.add_theme_color_override("font_color", Color(1.0, 0.28, 0.22, 1.0))
	else:
		_timer_label.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)


func update_rounds(p1_wins: int, p2_wins: int) -> void:
	for i in range(_p1_pips.size()):
		_set_pip_lit(_p1_pips[i], i < p1_wins, COLOR_FOCUS_GOLD)
	for i in range(_p2_pips.size()):
		_set_pip_lit(_p2_pips[i], i < p2_wins, COLOR_FOCUS_GOLD)


func show_banner(text: String, subtext: String = "", duration: float = 1.4) -> void:
	if not _banner_container:
		return
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()

	_banner_label.text = text
	_banner_sub_label.text = subtext
	_banner_sub_label.visible = not subtext.is_empty()
	_banner_container.visible = true
	_banner_container.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_banner_panel.pivot_offset = _banner_panel.size * 0.5
	_banner_panel.scale = Vector2(1.28, 1.28)

	var hold_time: float = maxf(duration - 0.38, 0.25)
	_banner_tween = create_tween().set_parallel(false)
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(_banner_container, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_property(_banner_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.set_parallel(false)
	_banner_tween.tween_interval(hold_time)
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(_banner_container, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_banner_tween.tween_property(_banner_panel, "scale", Vector2(0.92, 0.92), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_banner_tween.set_parallel(false)
	_banner_tween.tween_callback(func() -> void: _banner_container.visible = false)


func show_combo(player_id: int, count: int) -> void:
	if count < 2:
		return

	var container: VBoxContainer = _p1_combo_container if player_id == 1 else _p2_combo_container
	var num_label: Label = _p1_combo_num_label if player_id == 1 else _p2_combo_num_label
	var text_label: Label = _p1_combo_text_label if player_id == 1 else _p2_combo_text_label
	if not container:
		return

	var existing: Tween = _p1_combo_tween if player_id == 1 else _p2_combo_tween
	if existing and existing.is_valid():
		existing.kill()

	num_label.text = "%d HIT" % count
	text_label.text = "COMBO!" if count < 5 else "DRAGON COMBO!"
	container.visible = true
	container.modulate = Color.WHITE
	container.pivot_offset = container.size * 0.5
	container.scale = Vector2(1.32, 1.32)

	var tw: Tween = create_tween()
	tw.tween_property(container, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.95)
	tw.tween_property(container, "modulate:a", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: container.visible = false)

	if player_id == 1:
		_p1_combo_tween = tw
	else:
		_p2_combo_tween = tw


func show_match_end(winner_name: String) -> void:
	if not _match_end_overlay:
		return
	_hide_combos()
	if _banner_container:
		_banner_container.visible = false
	_winner_label.text = "%s WINS!" % winner_name.to_upper()
	_winner_sub_label.text = "CHAMPION OF THE SHAOLIN TEMPLE"
	_match_end_overlay.visible = true
	_match_end_overlay.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_end_idx = 0
	_nav_cooldown = 0.0
	_nav_last_dir = Vector2i.ZERO
	_menu_lockout = MENU_INPUT_LOCKOUT
	_sync_joy_edge_state()
	_refresh_match_end_focus()
	var tw: Tween = create_tween()
	tw.tween_property(_match_end_overlay, "modulate:a", 1.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func set_weapon_display(player_id: int, weapon_id: String) -> void:
	var resolved_id: String = weapon_id
	if _find_weapon_meta(resolved_id).is_empty():
		resolved_id = "fists"
	if player_id == 1:
		_p1_weapon_id = resolved_id
	else:
		_p2_weapon_id = resolved_id
	_refresh_weapon_buttons(player_id)
	_refresh_status_pill()


func set_camera_mode(mode_label: String) -> void:
	_camera_mode_text = mode_label.to_upper()
	_refresh_status_pill()


func set_ps1_enabled(enabled: bool) -> void:
	_ps1_enabled = enabled
	_refresh_status_pill()


# --- Controller & Menu Focus Helpers ---

func _is_title_active() -> bool:
	return _title_overlay != null and _title_overlay.visible


func _is_match_end_active() -> bool:
	return _match_end_overlay != null and _match_end_overlay.visible


func _read_joy_direction() -> Vector2i:
	var dx: int = 0
	var dy: int = 0

	if Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_DPAD_LEFT):
		dx = -1
	elif Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_DPAD_RIGHT):
		dx = 1
	if Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_DPAD_UP):
		dy = -1
	elif Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_DPAD_DOWN):
		dy = 1

	if dx == 0:
		var ax: float = Input.get_joy_axis(JOY_DEVICE, JOY_AXIS_LEFT_X)
		if ax <= -STICK_DEADZONE:
			dx = -1
		elif ax >= STICK_DEADZONE:
			dx = 1
	if dy == 0:
		var ay: float = Input.get_joy_axis(JOY_DEVICE, JOY_AXIS_LEFT_Y)
		if ay <= -STICK_DEADZONE:
			dy = -1
		elif ay >= STICK_DEADZONE:
			dy = 1

	return Vector2i(dx, dy)


func _reset_joy_edge_state() -> void:
	_nav_last_dir = Vector2i.ZERO
	_nav_cooldown = 0.0
	_prev_cross_down = false
	_prev_circle_down = false
	_prev_l1_down = false
	_prev_r1_down = false
	_prev_l2_down = false
	_prev_r2_down = false


func _sync_joy_edge_state() -> void:
	if not Input.get_connected_joypads().has(JOY_DEVICE):
		_reset_joy_edge_state()
		return
	_prev_cross_down = Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_A)
	_prev_circle_down = Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_B)
	_prev_l1_down = Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_LEFT_SHOULDER)
	_prev_r1_down = Input.is_joy_button_pressed(JOY_DEVICE, JOY_BUTTON_RIGHT_SHOULDER)
	_prev_l2_down = Input.get_joy_axis(JOY_DEVICE, JOY_AXIS_TRIGGER_LEFT) > TRIGGER_DEADZONE
	_prev_r2_down = Input.get_joy_axis(JOY_DEVICE, JOY_AXIS_TRIGGER_RIGHT) > TRIGGER_DEADZONE


func _get_focused_button() -> Button:
	if _is_match_end_active():
		if _end_buttons.is_empty():
			return null
		return _end_buttons[clampi(_end_idx, 0, _end_buttons.size() - 1)]
	if _title_rows.is_empty():
		return null
	var row: Array = _title_rows[clampi(_title_row, 0, _title_rows.size() - 1)]
	if row.is_empty():
		return null
	return row[clampi(_title_col, 0, row.size() - 1)] as Button


func _activate_focused_button() -> void:
	var btn: Button = _get_focused_button()
	if btn and is_instance_valid(btn):
		btn.pressed.emit()


func _trigger_match_end_menu() -> void:
	if _match_end_overlay:
		_match_end_overlay.visible = false
	menu_requested.emit()


func _cycle_weapon(player_id: int, delta_idx: int) -> void:
	if WEAPON_OPTIONS.is_empty():
		return
	var current_id: String = _p1_weapon_id if player_id == 1 else _p2_weapon_id
	var idx: int = 0
	for i in range(WEAPON_OPTIONS.size()):
		if str(WEAPON_OPTIONS[i]["id"]) == current_id:
			idx = i
			break
	var next_idx: int = posmod(idx + delta_idx, WEAPON_OPTIONS.size())
	var next_id: String = str(WEAPON_OPTIONS[next_idx]["id"])
	_on_weapon_button_pressed(player_id, next_id)


func _refresh_title_focus() -> void:
	if _title_rows.is_empty():
		return
	var focused_btn: Button = null
	if _title_row >= 0 and _title_row < _title_rows.size():
		var row: Array = _title_rows[_title_row]
		if _title_col >= 0 and _title_col < row.size():
			focused_btn = row[_title_col] as Button

	for r in range(_title_rows.size()):
		var row_arr: Array = _title_rows[r]
		for c in range(row_arr.size()):
			var btn := row_arr[c] as Button
			if not btn or not is_instance_valid(btn):
				continue
			var is_focused: bool = (btn == focused_btn)
			if r == 1 or r == 2:
				_apply_button_scale(btn, is_focused)
			else:
				_apply_menu_button_style(btn, is_focused, r == 0)

	_refresh_weapon_buttons(1)
	_refresh_weapon_buttons(2)


func _refresh_match_end_focus() -> void:
	for i in range(_end_buttons.size()):
		var btn: Button = _end_buttons[i]
		if not btn or not is_instance_valid(btn):
			continue
		_apply_menu_button_style(btn, i == _end_idx, true)


func _apply_menu_button_style(btn: Button, is_focused: bool, is_primary: bool) -> void:
	var base_bg: Color = _button_base_colors.get(btn, COLOR_LACQUER_SOFT)
	var border_col: Color = COLOR_FOCUS_GOLD if is_focused else (COLOR_GOLD if is_primary else COLOR_GOLD_DIM)
	var border_w: int = 3 if is_focused else (2 if is_primary else 1)
	var bg: Color = base_bg.lightened(0.14) if is_focused else base_bg
	var radius: int = 0 if is_primary else 2

	btn.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT if is_focused else (COLOR_IVORY if is_primary else COLOR_GOLD_BRIGHT))
	btn.add_theme_stylebox_override("normal", _make_panel_style(bg, border_col, border_w, radius))
	btn.add_theme_stylebox_override("hover", _make_panel_style(base_bg.lightened(0.18), COLOR_FOCUS_GOLD, 3, radius))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(base_bg.darkened(0.18), COLOR_FOCUS_GOLD, 3, radius))
	btn.add_theme_stylebox_override("focus", _make_panel_style(bg, COLOR_FOCUS_GOLD, 3, radius))
	_apply_button_scale(btn, is_focused)


func _apply_button_scale(btn: Button, is_focused: bool) -> void:
	var target: Vector2 = FOCUS_SCALE if is_focused else Vector2.ONE
	if btn.size.x > 0.0 and btn.size.y > 0.0:
		btn.pivot_offset = btn.size * 0.5
	else:
		btn.pivot_offset = btn.custom_minimum_size * 0.5

	var prev_tw: Tween = _button_scale_tweens.get(btn, null)
	if prev_tw and prev_tw.is_valid():
		prev_tw.kill()

	if btn.is_inside_tree():
		var tw: Tween = create_tween()
		tw.tween_property(btn, "scale", target, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_button_scale_tweens[btn] = tw
	else:
		btn.scale = target


func _is_title_button_focused(btn: Button) -> bool:
	if _title_rows.is_empty():
		return false
	var r: int = clampi(_title_row, 0, _title_rows.size() - 1)
	var row: Array = _title_rows[r]
	if row.is_empty():
		return false
	var c: int = clampi(_title_col, 0, row.size() - 1)
	return row[c] == btn


func _register_title_hover(btn: Button, row_idx: int, col_idx: int) -> void:
	btn.mouse_entered.connect(func() -> void:
		if not _is_title_active():
			return
		_title_row = row_idx
		_title_col = col_idx
		_refresh_title_focus()
	)


func _register_end_hover(btn: Button, idx: int) -> void:
	btn.mouse_entered.connect(func() -> void:
		if not _is_match_end_active():
			return
		_end_idx = idx
		_refresh_match_end_focus()
	)


func _get_health_bar_color(ratio_01: float) -> Color:
	var t: float = clampf(ratio_01, 0.0, 1.0)
	if t >= 0.5:
		return COLOR_P1_HP_MID.lerp(COLOR_P1_HP, (t - 0.5) * 2.0)
	return COLOR_P1_HP_LOW.lerp(COLOR_P1_HP_MID, t * 2.0)


# --- Internal UI construction ---

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_combat_hud()
	_build_banner()
	_build_combos()
	_build_title_overlay()
	_build_match_end_overlay()


func _build_combat_hud() -> void:
	_combat_hud = Control.new()
	_combat_hud.name = "CombatHUD"
	_combat_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combat_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_combat_hud)

	var top_margin := MarginContainer.new()
	top_margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_margin.add_theme_constant_override("margin_left", 28)
	top_margin.add_theme_constant_override("margin_right", 28)
	top_margin.add_theme_constant_override("margin_top", 18)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_hud.add_child(top_margin)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_child(top_row)

	# --- Left Fighter (P1) ---
	var p1_box := _create_fighter_block(1)
	top_row.add_child(p1_box)

	# --- Center Timer (Crisp Angular PS1 Frame) ---
	_timer_panel = PanelContainer.new()
	var timer_style := _make_panel_style(COLOR_LACQUER, COLOR_GOLD, 3, 0)
	timer_style.content_margin_left = 18
	timer_style.content_margin_right = 18
	timer_style.content_margin_top = 6
	timer_style.content_margin_bottom = 6
	_timer_panel.add_theme_stylebox_override("panel", timer_style)
	_timer_panel.custom_minimum_size = Vector2(98, 76)
	_timer_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_row.add_child(_timer_panel)

	var timer_vbox := VBoxContainer.new()
	timer_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	timer_vbox.add_theme_constant_override("separation", -4)
	_timer_panel.add_child(timer_vbox)

	var timer_title := Label.new()
	timer_title.text = "TIME"
	timer_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_title.add_theme_font_size_override("font_size", 11)
	timer_title.add_theme_color_override("font_color", COLOR_GOLD_DIM)
	timer_vbox.add_child(timer_title)

	_timer_label = Label.new()
	_timer_label.text = "99"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 42)
	_timer_label.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	_timer_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_timer_label.add_theme_constant_override("shadow_offset_y", 2)
	timer_vbox.add_child(_timer_label)

	# --- Right Fighter (P2) ---
	var p2_box := _create_fighter_block(2)
	top_row.add_child(p2_box)

	# --- Bottom-center unobtrusive status pill ---
	_build_bottom_status_pill()


func _create_fighter_block(player_id: int) -> VBoxContainer:
	var is_p1: bool = (player_id == 1)
	var block := VBoxContainer.new()
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.add_theme_constant_override("separation", 5)
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Header row: Name
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(header)

	var name_label := Label.new()
	name_label.text = "MASTER LIANG" if is_p1 else "MASTER SHEN"
	name_label.add_theme_font_size_override("font_size", 20)
	name_label.add_theme_color_override("font_color", COLOR_IVORY)
	name_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	name_label.add_theme_constant_override("shadow_offset_x", 2)
	name_label.add_theme_constant_override("shadow_offset_y", 2)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_p1 else HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(name_label)

	# Crisp angular PS1 health bar frame with trailing damage bar (corner_radius = 0)
	var hp_frame := PanelContainer.new()
	var frame_style := _make_panel_style(Color(0.05, 0.03, 0.02, 0.95), COLOR_GOLD, 2, 0)
	frame_style.content_margin_left = 3
	frame_style.content_margin_right = 3
	frame_style.content_margin_top = 3
	frame_style.content_margin_bottom = 3
	hp_frame.add_theme_stylebox_override("panel", frame_style)
	hp_frame.custom_minimum_size = Vector2(0, 30)
	block.add_child(hp_frame)

	var hp_stack := Control.new()
	hp_stack.custom_minimum_size = Vector2(0, 24)
	hp_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_frame.add_child(hp_stack)

	var trail_bar := ProgressBar.new()
	trail_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	trail_bar.min_value = 0.0
	trail_bar.max_value = 100.0
	trail_bar.value = 100.0
	trail_bar.show_percentage = false
	trail_bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_p1 else ProgressBar.FILL_END_TO_BEGIN
	trail_bar.add_theme_stylebox_override("background", _make_flat_box(Color(0.14, 0.08, 0.06, 0.96), 0))
	trail_bar.add_theme_stylebox_override("fill", _make_flat_box(COLOR_DAMAGE_TRAIL, 0))
	hp_stack.add_child(trail_bar)

	var hp_bar := ProgressBar.new()
	hp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_bar.min_value = 0.0
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.show_percentage = false
	hp_bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_p1 else ProgressBar.FILL_END_TO_BEGIN
	var empty_bg := StyleBoxEmpty.new()
	var hp_fill := _make_flat_box(COLOR_P1_HP, 0)
	hp_bar.add_theme_stylebox_override("background", empty_bg)
	hp_bar.add_theme_stylebox_override("fill", hp_fill)
	hp_stack.add_child(hp_bar)

	# Beneath health bar: Golden Chi bar + glowing gold round win stars (★ ★)
	var chi_row := HBoxContainer.new()
	chi_row.add_theme_constant_override("separation", 8)
	chi_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(chi_row)

	var chi_tag := Label.new()
	chi_tag.text = "CHI"
	chi_tag.add_theme_font_size_override("font_size", 12)
	chi_tag.add_theme_color_override("font_color", COLOR_FOCUS_GOLD)
	chi_tag.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	chi_tag.add_theme_constant_override("shadow_offset_y", 1)

	var chi_bar := ProgressBar.new()
	chi_bar.custom_minimum_size = Vector2(215, 11)
	chi_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chi_bar.min_value = 0.0
	chi_bar.max_value = 100.0
	chi_bar.value = 0.0
	chi_bar.show_percentage = false
	chi_bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_p1 else ProgressBar.FILL_END_TO_BEGIN
	var chi_bg := _make_panel_style(Color(0.08, 0.06, 0.03, 0.94), COLOR_GOLD_DIM, 1, 0)
	var chi_fill := _make_flat_box(COLOR_CHI_GOLD, 0)
	chi_bar.add_theme_stylebox_override("background", chi_bg)
	chi_bar.add_theme_stylebox_override("fill", chi_fill)

	var chi_ready := Label.new()
	chi_ready.text = "MAX!"
	chi_ready.visible = false
	chi_ready.add_theme_font_size_override("font_size", 12)
	chi_ready.add_theme_color_override("font_color", COLOR_CHI_FULL)
	chi_ready.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	chi_ready.add_theme_constant_override("shadow_offset_y", 1)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var pips_row := HBoxContainer.new()
	pips_row.add_theme_constant_override("separation", 6)
	pips_row.alignment = BoxContainer.ALIGNMENT_CENTER

	var pips_array: Array[Panel] = []
	for _i in range(2):
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(22, 22)
		pip.add_theme_stylebox_override("panel", _make_panel_style(COLOR_PIP_OFF, COLOR_GOLD_DIM, 1, 0))
		var star := Label.new()
		star.name = "Star"
		star.text = "★"
		star.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		star.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		star.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		star.add_theme_font_size_override("font_size", 15)
		star.add_theme_color_override("font_color", COLOR_STAR_OFF)
		star.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
		star.add_theme_constant_override("shadow_offset_y", 1)
		pip.add_child(star)
		pips_row.add_child(pip)
		pips_array.append(pip)

	if is_p1:
		chi_row.add_child(chi_tag)
		chi_row.add_child(chi_bar)
		chi_row.add_child(chi_ready)
		chi_row.add_child(spacer)
		chi_row.add_child(pips_row)
		_p1_name_label = name_label
		_p1_pips = pips_array
		_p1_hp_bar = hp_bar
		_p1_hp_trail = trail_bar
		_p1_hp_fill = hp_fill
		_p1_chi_bar = chi_bar
		_p1_chi_fill = chi_fill
		_p1_chi_ready_label = chi_ready
	else:
		chi_row.add_child(pips_row)
		chi_row.add_child(spacer)
		chi_row.add_child(chi_ready)
		chi_row.add_child(chi_bar)
		chi_row.add_child(chi_tag)
		_p2_name_label = name_label
		_p2_pips = pips_array
		_p2_hp_bar = hp_bar
		_p2_hp_trail = trail_bar
		_p2_hp_fill = hp_fill
		_p2_chi_bar = chi_bar
		_p2_chi_fill = chi_fill
		_p2_chi_ready_label = chi_ready

	return block


func _build_banner() -> void:
	_banner_container = CenterContainer.new()
	_banner_container.name = "RoundBanner"
	_banner_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_container.visible = false
	_root.add_child(_banner_container)

	_banner_panel = PanelContainer.new()
	var style := _make_panel_style(Color(0.08, 0.03, 0.02, 0.88), COLOR_GOLD, 3, 2)
	style.content_margin_left = 54
	style.content_margin_right = 54
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	_banner_panel.add_theme_stylebox_override("panel", style)
	_banner_container.add_child(_banner_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)
	_banner_panel.add_child(vbox)

	_banner_label = Label.new()
	_banner_label.text = "ROUND 1"
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_font_size_override("font_size", 64)
	_banner_label.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	_banner_label.add_theme_color_override("font_shadow_color", Color(0.25, 0.02, 0.0, 0.95))
	_banner_label.add_theme_constant_override("shadow_offset_x", 3)
	_banner_label.add_theme_constant_override("shadow_offset_y", 4)
	vbox.add_child(_banner_label)

	_banner_sub_label = Label.new()
	_banner_sub_label.text = ""
	_banner_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub_label.add_theme_font_size_override("font_size", 20)
	_banner_sub_label.add_theme_color_override("font_color", COLOR_IVORY)
	vbox.add_child(_banner_sub_label)


func _build_combos() -> void:
	_p1_combo_container = _create_combo_callout(true)
	_p1_combo_container.position = Vector2(56, 175)
	_root.add_child(_p1_combo_container)

	_p2_combo_container = _create_combo_callout(false)
	_p2_combo_container.anchor_left = 1.0
	_p2_combo_container.anchor_right = 1.0
	_p2_combo_container.offset_left = -276
	_p2_combo_container.offset_right = -56
	_p2_combo_container.offset_top = 175
	_p2_combo_container.offset_bottom = 265
	_root.add_child(_p2_combo_container)


func _create_combo_callout(is_p1: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.visible = false
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", -4)
	box.custom_minimum_size = Vector2(220, 90)

	var num := Label.new()
	num.text = "2 HIT"
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_p1 else HORIZONTAL_ALIGNMENT_RIGHT
	num.add_theme_font_size_override("font_size", 42)
	num.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT if is_p1 else Color(1.0, 0.56, 0.42, 1.0))
	num.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	num.add_theme_constant_override("shadow_offset_x", 2)
	num.add_theme_constant_override("shadow_offset_y", 3)
	box.add_child(num)

	var sub := Label.new()
	sub.text = "COMBO!"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_p1 else HORIZONTAL_ALIGNMENT_RIGHT
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", COLOR_IVORY)
	sub.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	sub.add_theme_constant_override("shadow_offset_y", 2)
	box.add_child(sub)

	if is_p1:
		_p1_combo_num_label = num
		_p1_combo_text_label = sub
	else:
		_p2_combo_num_label = num
		_p2_combo_text_label = sub

	return box


func _build_title_overlay() -> void:
	_title_overlay = Control.new()
	_title_overlay.name = "TitleOverlay"
	_title_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_title_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.05, 0.02, 0.01, 0.56)
	_title_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_overlay.add_child(center)

	var card := PanelContainer.new()
	var card_style := _make_panel_style(COLOR_LACQUER, COLOR_GOLD, 3, 2)
	card_style.content_margin_left = 36
	card_style.content_margin_right = 36
	card_style.content_margin_top = 18
	card_style.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var crest := Label.new()
	crest.text = "少 林 爭 鋒"
	crest.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crest.add_theme_font_size_override("font_size", 18)
	crest.add_theme_color_override("font_color", COLOR_GOLD)
	vbox.add_child(crest)

	var title := Label.new()
	title.text = "SHAOLIN CLASH"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	title.add_theme_color_override("font_shadow_color", Color(0.32, 0.03, 0.0, 0.95))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 4)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "MASTER LIANG  VS  MASTER SHEN  •  BEST OF 3 ROUNDS"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", COLOR_MUTED)
	vbox.add_child(subtitle)

	# Row 0: Primary play buttons (1P VS AI / 2P LOCAL)
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)

	var vs_ai_btn := _create_styled_button("1P VS AI", COLOR_SAFFRON)
	vs_ai_btn.custom_minimum_size = Vector2(200, 46)
	vs_ai_btn.pressed.connect(func() -> void: mode_selected.emit(true))
	_register_title_hover(vs_ai_btn, 0, 0)
	btn_row.add_child(vs_ai_btn)

	var vs_p2_btn := _create_styled_button("2P LOCAL", COLOR_CRIMSON)
	vs_p2_btn.custom_minimum_size = Vector2(200, 46)
	vs_p2_btn.pressed.connect(func() -> void: mode_selected.emit(false))
	_register_title_hover(vs_p2_btn, 0, 1)
	btn_row.add_child(vs_p2_btn)

	# --- Weapon Loadout Selector (Row 1: P1, Row 2: P2) ---
	var loadout_panel := PanelContainer.new()
	var loadout_style := _make_panel_style(COLOR_LACQUER_SOFT, COLOR_GOLD_DIM, 2, 2)
	loadout_style.content_margin_left = 20
	loadout_style.content_margin_right = 20
	loadout_style.content_margin_top = 10
	loadout_style.content_margin_bottom = 10
	loadout_panel.add_theme_stylebox_override("panel", loadout_style)
	vbox.add_child(loadout_panel)

	var loadout_vbox := VBoxContainer.new()
	loadout_vbox.add_theme_constant_override("separation", 8)
	loadout_panel.add_child(loadout_vbox)

	var loadout_title := Label.new()
	loadout_title.text = "WEAPON LOADOUT  (L1/R1: P1  ·  L2/R2: P2)"
	loadout_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loadout_title.add_theme_font_size_override("font_size", 12)
	loadout_title.add_theme_color_override("font_color", COLOR_GOLD)
	loadout_vbox.add_child(loadout_title)

	var loadout_hbox := HBoxContainer.new()
	loadout_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	loadout_hbox.add_theme_constant_override("separation", 24)
	loadout_vbox.add_child(loadout_hbox)

	loadout_hbox.add_child(_create_weapon_selector_column(1, "P1 — MASTER LIANG", COLOR_P1_ACCENT))
	loadout_hbox.add_child(VSeparator.new())
	loadout_hbox.add_child(_create_weapon_selector_column(2, "P2 — MASTER SHEN", COLOR_P2_ACCENT))

	# Controls Card (Keyboard + PS5 DualSense)
	var controls_panel := PanelContainer.new()
	var controls_style := _make_panel_style(COLOR_LACQUER_SOFT, COLOR_GOLD_DIM, 2, 2)
	controls_style.content_margin_left = 20
	controls_style.content_margin_right = 20
	controls_style.content_margin_top = 10
	controls_style.content_margin_bottom = 10
	controls_panel.add_theme_stylebox_override("panel", controls_style)
	vbox.add_child(controls_panel)

	var controls_hbox := HBoxContainer.new()
	controls_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	controls_hbox.add_theme_constant_override("separation", 28)
	controls_panel.add_child(controls_hbox)

	controls_hbox.add_child(_create_controls_column("KEYBOARD (P1 / P2)", COLOR_P1_ACCENT, [
		"P1: WASD 3D Move · Space Jump · Shift Dodge",
		"P1: F Light · G Heavy · H Chi Wave · S Block",
		"P2: Arrows Move · J/K/L Attacks",
		"V : Cam Toggle   |   F2 : PS1 Shader",
	]))

	var sep := VSeparator.new()
	controls_hbox.add_child(sep)

	controls_hbox.add_child(_create_controls_column("PS5 DUALSENSE", COLOR_FOCUS_GOLD, [
		"L-Stick : 3D Move   |   × : Jump",
		"□ : Light   |   △ : Heavy   |   ○ : Dodge",
		"L1 / L2 : Block   |   R1 / R2 : Chi Wave",
		"R3 : Toggle 3rd-Person / Side-View Cam",
	]))

	# Row 3: Quick toggle buttons on title screen
	var toggle_row := HBoxContainer.new()
	toggle_row.alignment = BoxContainer.ALIGNMENT_CENTER
	toggle_row.add_theme_constant_override("separation", 14)
	vbox.add_child(toggle_row)

	var cam_toggle_btn := _create_small_pill_button("CAMERA [V / R3]")
	cam_toggle_btn.pressed.connect(func() -> void: camera_toggled.emit())
	_register_title_hover(cam_toggle_btn, 3, 0)
	toggle_row.add_child(cam_toggle_btn)

	var ps1_toggle_btn := _create_small_pill_button("PS1 RETRO [F2]")
	ps1_toggle_btn.pressed.connect(func() -> void: ps1_toggled.emit())
	_register_title_hover(ps1_toggle_btn, 3, 1)
	toggle_row.add_child(ps1_toggle_btn)

	# Bottom controller prompt hint
	var prompt_hint := Label.new()
	prompt_hint.name = "ControllerPromptHint"
	prompt_hint.text = "[D-Pad / Stick] Navigate  ·  [× / Enter] Select  ·  [L1/R1] P1 Weapon  ·  [F11] Fullscreen"
	prompt_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_hint.add_theme_font_size_override("font_size", 11)
	prompt_hint.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	prompt_hint.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	prompt_hint.add_theme_constant_override("shadow_offset_y", 1)
	vbox.add_child(prompt_hint)

	# Build ordered focus matrix for Title Screen navigation
	var p1_row: Array = []
	var p2_row: Array = []
	for opt in WEAPON_OPTIONS:
		var wid: String = str(opt["id"])
		if _p1_weapon_buttons.has(wid):
			p1_row.append(_p1_weapon_buttons[wid])
		if _p2_weapon_buttons.has(wid):
			p2_row.append(_p2_weapon_buttons[wid])

	_title_rows = [
		[vs_ai_btn, vs_p2_btn],
		p1_row,
		p2_row,
		[cam_toggle_btn, ps1_toggle_btn],
	]

	_refresh_title_focus()
	_refresh_status_pill()


func _create_controls_column(heading: String, accent: Color, lines: Array[String]) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)

	var head := Label.new()
	head.text = heading
	head.add_theme_font_size_override("font_size", 14)
	head.add_theme_color_override("font_color", accent)
	col.add_child(head)

	for line in lines:
		var lbl := Label.new()
		lbl.text = line
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", COLOR_IVORY)
		col.add_child(lbl)

	return col


func _create_weapon_selector_column(player_id: int, heading: String, accent: Color) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)

	var head := Label.new()
	head.text = heading
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 13)
	head.add_theme_color_override("font_color", accent)
	col.add_child(head)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 6)
	col.add_child(btn_row)

	var target_dict: Dictionary = _p1_weapon_buttons if player_id == 1 else _p2_weapon_buttons
	target_dict.clear()

	var row_idx: int = 1 if player_id == 1 else 2
	for i in range(WEAPON_OPTIONS.size()):
		var opt: Dictionary = WEAPON_OPTIONS[i]
		var wid: String = str(opt["id"])
		var btn := Button.new()
		btn.text = str(opt["label"])
		btn.custom_minimum_size = Vector2(88, 30)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		btn.tooltip_text = str(opt["tag"])
		btn.pressed.connect(func() -> void: _on_weapon_button_pressed(player_id, wid))
		_register_title_hover(btn, row_idx, i)
		btn_row.add_child(btn)
		target_dict[wid] = btn

	var tag_lbl := Label.new()
	tag_lbl.text = str(WEAPON_OPTIONS[0]["tag"])
	tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	col.add_child(tag_lbl)

	if player_id == 1:
		_p1_weapon_tag_label = tag_lbl
	else:
		_p2_weapon_tag_label = tag_lbl

	return col


func _on_weapon_button_pressed(player_id: int, weapon_id: String) -> void:
	set_weapon_display(player_id, weapon_id)
	weapon_changed.emit(player_id, weapon_id)


func _refresh_weapon_buttons(player_id: int) -> void:
	var active_id: String = _p1_weapon_id if player_id == 1 else _p2_weapon_id
	var accent: Color = COLOR_SAFFRON if player_id == 1 else COLOR_CRIMSON
	var dict: Dictionary = _p1_weapon_buttons if player_id == 1 else _p2_weapon_buttons

	for wid_key in dict.keys():
		var btn: Button = dict[wid_key]
		if not is_instance_valid(btn):
			continue
		var selected: bool = (str(wid_key) == active_id)
		var is_focused: bool = _is_title_button_focused(btn)
		var border_col: Color = COLOR_FOCUS_GOLD if is_focused else (COLOR_GOLD_BRIGHT if selected else COLOR_GOLD_DIM)
		var border_w: int = 3 if is_focused else (2 if selected else 1)

		if selected:
			btn.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
			btn.add_theme_stylebox_override("normal", _make_panel_style(accent, border_col, border_w, 2))
			btn.add_theme_stylebox_override("hover", _make_panel_style(accent.lightened(0.14), COLOR_FOCUS_GOLD, 3, 2))
			btn.add_theme_stylebox_override("pressed", _make_panel_style(accent.darkened(0.12), COLOR_FOCUS_GOLD, 3, 2))
			btn.add_theme_stylebox_override("focus", _make_panel_style(accent, COLOR_FOCUS_GOLD, 3, 2))
		else:
			var bg: Color = COLOR_LACQUER_SOFT.lightened(0.12) if is_focused else COLOR_LACQUER_SOFT
			btn.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT if is_focused else COLOR_IVORY)
			btn.add_theme_stylebox_override("normal", _make_panel_style(bg, border_col, border_w, 2))
			btn.add_theme_stylebox_override("hover", _make_panel_style(COLOR_LACQUER_SOFT.lightened(0.18), COLOR_FOCUS_GOLD, 3, 2))
			btn.add_theme_stylebox_override("pressed", _make_panel_style(accent.darkened(0.25), COLOR_FOCUS_GOLD, 3, 2))
			btn.add_theme_stylebox_override("focus", _make_panel_style(bg, COLOR_FOCUS_GOLD, 3, 2))

	var meta := _find_weapon_meta(active_id)
	var tag_lbl: Label = _p1_weapon_tag_label if player_id == 1 else _p2_weapon_tag_label
	if tag_lbl and not meta.is_empty():
		tag_lbl.text = "%s  (%s)" % [str(meta["label"]).to_upper(), str(meta["tag"])]


func _build_bottom_status_pill() -> void:
	var bottom_margin := MarginContainer.new()
	bottom_margin.name = "BottomStatusPill"
	bottom_margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_margin.add_theme_constant_override("margin_bottom", 10)
	bottom_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_hud.add_child(bottom_margin)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_margin.add_child(center)

	var pill := PanelContainer.new()
	var pill_style := _make_panel_style(Color(0.06, 0.04, 0.03, 0.72), COLOR_GOLD_DIM, 1, 2)
	pill_style.content_margin_left = 14
	pill_style.content_margin_right = 14
	pill_style.content_margin_top = 4
	pill_style.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", pill_style)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(pill)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(row)

	_status_pill_label = Label.new()
	_status_pill_label.add_theme_font_size_override("font_size", 11)
	_status_pill_label.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	row.add_child(_status_pill_label)

	var vsep := VSeparator.new()
	row.add_child(vsep)

	_status_weapons_label = Label.new()
	_status_weapons_label.add_theme_font_size_override("font_size", 11)
	_status_weapons_label.add_theme_color_override("font_color", COLOR_MUTED)
	row.add_child(_status_weapons_label)

	_refresh_status_pill()


func _refresh_status_pill() -> void:
	if _status_pill_label:
		var ps1_tag: String = "ON" if _ps1_enabled else "OFF"
		_status_pill_label.text = "CAM: %s [V/R3]  ·  PS1: %s [F2]" % [_camera_mode_text, ps1_tag]
	if _status_weapons_label:
		var p1_label: String = _get_weapon_label(_p1_weapon_id)
		var p2_label: String = _get_weapon_label(_p2_weapon_id)
		_status_weapons_label.text = "P1: %s  ·  P2: %s" % [p1_label, p2_label]


func _find_weapon_meta(weapon_id: String) -> Dictionary:
	for opt in WEAPON_OPTIONS:
		if str(opt["id"]) == weapon_id:
			return opt
	return {}


func _get_weapon_label(weapon_id: String) -> String:
	var meta := _find_weapon_meta(weapon_id)
	return str(meta["label"]) if not meta.is_empty() else "Iron Fist"


func _create_small_pill_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(152, 30)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_LACQUER_SOFT, COLOR_GOLD_DIM, 1, 2))
	btn.add_theme_stylebox_override("hover", _make_panel_style(COLOR_LACQUER_SOFT.lightened(0.18), COLOR_FOCUS_GOLD, 3, 2))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(COLOR_SAFFRON.darkened(0.2), COLOR_FOCUS_GOLD, 3, 2))
	btn.add_theme_stylebox_override("focus", _make_panel_style(COLOR_LACQUER_SOFT, COLOR_FOCUS_GOLD, 3, 2))
	_button_base_colors[btn] = COLOR_LACQUER_SOFT
	return btn


func _build_match_end_overlay() -> void:
	_match_end_overlay = Control.new()
	_match_end_overlay.name = "MatchEndOverlay"
	_match_end_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_match_end_overlay.visible = false
	_root.add_child(_match_end_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.02, 0.01, 0.62)
	_match_end_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_match_end_overlay.add_child(center)

	var card := PanelContainer.new()
	var card_style := _make_panel_style(COLOR_LACQUER, COLOR_GOLD, 3, 2)
	card_style.content_margin_left = 54
	card_style.content_margin_right = 54
	card_style.content_margin_top = 34
	card_style.content_margin_bottom = 30
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	card.add_child(vbox)

	_winner_sub_label = Label.new()
	_winner_sub_label.text = "CHAMPION OF THE SHAOLIN TEMPLE"
	_winner_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_sub_label.add_theme_font_size_override("font_size", 14)
	_winner_sub_label.add_theme_color_override("font_color", COLOR_GOLD)
	vbox.add_child(_winner_sub_label)

	_winner_label = Label.new()
	_winner_label.text = "MASTER LIANG WINS!"
	_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_label.add_theme_font_size_override("font_size", 50)
	_winner_label.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	_winner_label.add_theme_color_override("font_shadow_color", Color(0.32, 0.03, 0.0, 0.95))
	_winner_label.add_theme_constant_override("shadow_offset_x", 3)
	_winner_label.add_theme_constant_override("shadow_offset_y", 4)
	vbox.add_child(_winner_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)

	var rematch_btn := _create_styled_button("REMATCH", COLOR_SAFFRON)
	rematch_btn.pressed.connect(func() -> void:
		_match_end_overlay.visible = false
		rematch_requested.emit()
	)
	_register_end_hover(rematch_btn, 0)
	btn_row.add_child(rematch_btn)

	var menu_btn := _create_styled_button("MAIN MENU", COLOR_CRIMSON)
	menu_btn.pressed.connect(func() -> void:
		_match_end_overlay.visible = false
		menu_requested.emit()
	)
	_register_end_hover(menu_btn, 1)
	btn_row.add_child(menu_btn)

	_end_buttons = [rematch_btn, menu_btn]

	var end_hint := Label.new()
	end_hint.text = "[D-Pad / Stick] Navigate  ·  [× / Enter] Select  ·  [○ / Esc] Main Menu"
	end_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_hint.add_theme_font_size_override("font_size", 11)
	end_hint.add_theme_color_override("font_color", COLOR_MUTED)
	vbox.add_child(end_hint)


func _create_styled_button(text: String, bg_color: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(210, 52)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_color_override("font_color", COLOR_IVORY)
	btn.add_theme_color_override("font_hover_color", COLOR_GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", _make_panel_style(bg_color, COLOR_GOLD, 2, 0))
	btn.add_theme_stylebox_override("hover", _make_panel_style(bg_color.lightened(0.16), COLOR_FOCUS_GOLD, 3, 0))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(bg_color.darkened(0.18), COLOR_FOCUS_GOLD, 3, 0))
	btn.add_theme_stylebox_override("focus", _make_panel_style(bg_color.lightened(0.12), COLOR_FOCUS_GOLD, 3, 0))
	_button_base_colors[btn] = bg_color
	return btn


func _hide_combos() -> void:
	if _p1_combo_container:
		_p1_combo_container.visible = false
	if _p2_combo_container:
		_p2_combo_container.visible = false


func _set_pip_lit(pip: Panel, lit: bool, color: Color) -> void:
	var star := pip.get_node_or_null("Star") as Label
	if lit:
		pip.add_theme_stylebox_override("panel", _make_panel_style(Color(0.28, 0.16, 0.02, 0.96), COLOR_GOLD_BRIGHT, 2, 0))
		if star:
			star.add_theme_color_override("font_color", color)
			star.add_theme_color_override("font_shadow_color", Color(1.0, 0.72, 0.08, 0.85))
			star.add_theme_constant_override("shadow_offset_x", 0)
			star.add_theme_constant_override("shadow_offset_y", 0)
	else:
		pip.add_theme_stylebox_override("panel", _make_panel_style(COLOR_PIP_OFF, COLOR_GOLD_DIM, 1, 0))
		if star:
			star.add_theme_color_override("font_color", COLOR_STAR_OFF)
			star.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
			star.add_theme_constant_override("shadow_offset_x", 0)
			star.add_theme_constant_override("shadow_offset_y", 1)


func _make_panel_style(bg: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_width
	sb.border_width_right = border_width
	sb.border_width_top = border_width
	sb.border_width_bottom = border_width
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb


func _make_flat_box(bg: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb
