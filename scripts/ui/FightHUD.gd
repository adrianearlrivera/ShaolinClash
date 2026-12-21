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

# --- Palette ---
const COLOR_LACQUER := Color(0.06, 0.04, 0.03, 0.88)
const COLOR_LACQUER_SOFT := Color(0.09, 0.06, 0.04, 0.78)
const COLOR_GOLD := Color(0.95, 0.76, 0.28, 1.0)
const COLOR_GOLD_DIM := Color(0.55, 0.42, 0.16, 0.9)
const COLOR_GOLD_BRIGHT := Color(1.0, 0.91, 0.55, 1.0)
const COLOR_IVORY := Color(0.98, 0.94, 0.85, 1.0)
const COLOR_MUTED := Color(0.78, 0.72, 0.62, 1.0)
const COLOR_P1_HP := Color(0.96, 0.64, 0.08, 1.0)
const COLOR_P1_HP_LOW := Color(1.0, 0.32, 0.12, 1.0)
const COLOR_P2_HP := Color(0.84, 0.17, 0.19, 1.0)
const COLOR_P2_HP_LOW := Color(1.0, 0.36, 0.24, 1.0)
const COLOR_DAMAGE_TRAIL := Color(1.0, 0.92, 0.68, 0.9)
const COLOR_CHI_BLUE := Color(0.22, 0.68, 0.98, 1.0)
const COLOR_CHI_FULL := Color(1.0, 0.84, 0.25, 1.0)
const COLOR_PIP_OFF := Color(0.18, 0.14, 0.10, 0.95)
const COLOR_CRIMSON := Color(0.68, 0.12, 0.12, 1.0)
const COLOR_SAFFRON := Color(0.85, 0.52, 0.08, 1.0)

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


# --- Public API ---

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

	if player_id == 1:
		if not _p1_hp_bar:
			return
		var prev_val: float = _p1_hp_trail.value
		_p1_hp_bar.value = ratio
		_p1_hp_fill.bg_color = COLOR_P1_HP_LOW if ratio <= 28.0 else COLOR_P1_HP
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
		_p2_hp_fill.bg_color = COLOR_P2_HP_LOW if ratio <= 28.0 else COLOR_P2_HP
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
		_p1_chi_fill.bg_color = COLOR_CHI_FULL if is_full else COLOR_CHI_BLUE
		_p1_chi_ready_label.visible = is_full
	else:
		if not _p2_chi_bar:
			return
		_p2_chi_bar.value = ratio
		_p2_chi_fill.bg_color = COLOR_CHI_FULL if is_full else COLOR_CHI_BLUE
		_p2_chi_ready_label.visible = is_full


func update_timer(seconds: int) -> void:
	if not _timer_label:
		return
	var clamped: int = maxi(seconds, 0)
	_timer_label.text = "%02d" % clamped
	if clamped <= 15:
		_timer_label.add_theme_color_override("font_color", Color(1.0, 0.34, 0.28, 1.0))
	else:
		_timer_label.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)


func update_rounds(p1_wins: int, p2_wins: int) -> void:
	for i in range(_p1_pips.size()):
		_set_pip_lit(_p1_pips[i], i < p1_wins, COLOR_P1_HP)
	for i in range(_p2_pips.size()):
		_set_pip_lit(_p2_pips[i], i < p2_wins, COLOR_P2_HP)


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
	top_row.add_theme_constant_override("separation", 18)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_child(top_row)

	# --- Left Fighter (P1) ---
	var p1_box := _create_fighter_block(1)
	top_row.add_child(p1_box)

	# --- Center Timer ---
	_timer_panel = PanelContainer.new()
	var timer_style := _make_panel_style(COLOR_LACQUER, COLOR_GOLD, 3, 10)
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
	_timer_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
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
	block.add_theme_constant_override("separation", 6)
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Header row: Name + Round win pips
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(header)

	var name_label := Label.new()
	name_label.text = "MASTER LIANG" if is_p1 else "MASTER SHEN"
	name_label.add_theme_font_size_override("font_size", 20)
	name_label.add_theme_color_override("font_color", COLOR_IVORY)
	name_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	name_label.add_theme_constant_override("shadow_offset_x", 2)
	name_label.add_theme_constant_override("shadow_offset_y", 2)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_p1 else HORIZONTAL_ALIGNMENT_RIGHT

	var pips_row := HBoxContainer.new()
	pips_row.add_theme_constant_override("separation", 8)
	pips_row.alignment = BoxContainer.ALIGNMENT_CENTER

	var pips_array: Array[Panel] = []
	for _i in range(2):
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(18, 18)
		pip.add_theme_stylebox_override("panel", _make_panel_style(COLOR_PIP_OFF, COLOR_GOLD_DIM, 2, 9))
		pips_row.add_child(pip)
		pips_array.append(pip)

	if is_p1:
		header.add_child(name_label)
		header.add_child(pips_row)
		_p1_name_label = name_label
		_p1_pips = pips_array
	else:
		header.add_child(pips_row)
		header.add_child(name_label)
		_p2_name_label = name_label
		_p2_pips = pips_array

	# Health bar frame with trailing damage bar
	var hp_frame := PanelContainer.new()
	var frame_style := _make_panel_style(Color(0.08, 0.05, 0.04, 0.92), COLOR_GOLD, 2, 4)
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
	trail_bar.add_theme_stylebox_override("background", _make_flat_box(Color(0.16, 0.11, 0.09, 0.95), 2))
	trail_bar.add_theme_stylebox_override("fill", _make_flat_box(COLOR_DAMAGE_TRAIL, 2))
	hp_stack.add_child(trail_bar)

	var hp_bar := ProgressBar.new()
	hp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_bar.min_value = 0.0
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.show_percentage = false
	hp_bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_p1 else ProgressBar.FILL_END_TO_BEGIN
	var empty_bg := StyleBoxEmpty.new()
	var hp_fill := _make_flat_box(COLOR_P1_HP if is_p1 else COLOR_P2_HP, 2)
	hp_bar.add_theme_stylebox_override("background", empty_bg)
	hp_bar.add_theme_stylebox_override("fill", hp_fill)
	hp_stack.add_child(hp_bar)

	# Chi gauge row
	var chi_row := HBoxContainer.new()
	chi_row.add_theme_constant_override("separation", 8)
	chi_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(chi_row)

	var chi_tag := Label.new()
	chi_tag.text = "CHI"
	chi_tag.add_theme_font_size_override("font_size", 12)
	chi_tag.add_theme_color_override("font_color", COLOR_CHI_BLUE)
	chi_tag.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	chi_tag.add_theme_constant_override("shadow_offset_y", 1)

	var chi_bar := ProgressBar.new()
	chi_bar.custom_minimum_size = Vector2(230, 12)
	chi_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chi_bar.min_value = 0.0
	chi_bar.max_value = 100.0
	chi_bar.value = 0.0
	chi_bar.show_percentage = false
	chi_bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_p1 else ProgressBar.FILL_END_TO_BEGIN
	var chi_bg := _make_panel_style(Color(0.06, 0.08, 0.12, 0.9), COLOR_GOLD_DIM, 1, 3)
	var chi_fill := _make_flat_box(COLOR_CHI_BLUE, 2)
	chi_bar.add_theme_stylebox_override("background", chi_bg)
	chi_bar.add_theme_stylebox_override("fill", chi_fill)

	var chi_ready := Label.new()
	chi_ready.text = "MAX!"
	chi_ready.visible = false
	chi_ready.add_theme_font_size_override("font_size", 12)
	chi_ready.add_theme_color_override("font_color", COLOR_CHI_FULL)
	chi_ready.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	chi_ready.add_theme_constant_override("shadow_offset_y", 1)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if is_p1:
		chi_row.add_child(chi_tag)
		chi_row.add_child(chi_bar)
		chi_row.add_child(chi_ready)
		chi_row.add_child(spacer)
		_p1_hp_bar = hp_bar
		_p1_hp_trail = trail_bar
		_p1_hp_fill = hp_fill
		_p1_chi_bar = chi_bar
		_p1_chi_fill = chi_fill
		_p1_chi_ready_label = chi_ready
	else:
		chi_row.add_child(spacer)
		chi_row.add_child(chi_ready)
		chi_row.add_child(chi_bar)
		chi_row.add_child(chi_tag)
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
	var style := _make_panel_style(Color(0.08, 0.03, 0.02, 0.86), COLOR_GOLD, 3, 12)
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
	var card_style := _make_panel_style(COLOR_LACQUER, COLOR_GOLD, 3, 14)
	card_style.content_margin_left = 36
	card_style.content_margin_right = 36
	card_style.content_margin_top = 20
	card_style.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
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

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)

	var vs_ai_btn := _create_styled_button("1P VS AI", COLOR_SAFFRON)
	vs_ai_btn.custom_minimum_size = Vector2(200, 46)
	vs_ai_btn.pressed.connect(func() -> void: mode_selected.emit(true))
	btn_row.add_child(vs_ai_btn)

	var vs_p2_btn := _create_styled_button("2P LOCAL", COLOR_CRIMSON)
	vs_p2_btn.custom_minimum_size = Vector2(200, 46)
	vs_p2_btn.pressed.connect(func() -> void: mode_selected.emit(false))
	btn_row.add_child(vs_p2_btn)

	# --- Weapon Loadout Selector ---
	var loadout_panel := PanelContainer.new()
	var loadout_style := _make_panel_style(COLOR_LACQUER_SOFT, COLOR_GOLD_DIM, 2, 10)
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
	loadout_title.text = "WEAPON LOADOUT"
	loadout_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loadout_title.add_theme_font_size_override("font_size", 12)
	loadout_title.add_theme_color_override("font_color", COLOR_GOLD)
	loadout_vbox.add_child(loadout_title)

	var loadout_hbox := HBoxContainer.new()
	loadout_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	loadout_hbox.add_theme_constant_override("separation", 24)
	loadout_vbox.add_child(loadout_hbox)

	loadout_hbox.add_child(_create_weapon_selector_column(1, "P1 — MASTER LIANG", COLOR_P1_HP))
	loadout_hbox.add_child(VSeparator.new())
	loadout_hbox.add_child(_create_weapon_selector_column(2, "P2 — MASTER SHEN", COLOR_P2_HP))

	# Controls Card (Keyboard + PS5 DualSense)
	var controls_panel := PanelContainer.new()
	var controls_style := _make_panel_style(COLOR_LACQUER_SOFT, COLOR_GOLD_DIM, 2, 10)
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

	controls_hbox.add_child(_create_controls_column("KEYBOARD (P1 / P2)", COLOR_P1_HP, [
		"P1: WASD 3D Move · Space Jump · Shift Dodge",
		"P1: F Light · G Heavy · H Chi Wave · S Block",
		"P2: Arrows Move · J/K/L Attacks",
		"V : Cam Toggle   |   F2 : PS1 Shader",
	]))

	var sep := VSeparator.new()
	controls_hbox.add_child(sep)

	controls_hbox.add_child(_create_controls_column("PS5 DUALSENSE", COLOR_CHI_BLUE, [
		"L-Stick : 3D Move   |   × : Jump",
		"□ : Light   |   △ : Heavy   |   ○ : Dodge",
		"L1 / L2 : Block   |   R1 / R2 : Chi Wave",
		"R3 : Toggle 3rd-Person / Side-View Cam",
	]))

	# Quick toggle buttons on title screen
	var toggle_row := HBoxContainer.new()
	toggle_row.alignment = BoxContainer.ALIGNMENT_CENTER
	toggle_row.add_theme_constant_override("separation", 14)
	vbox.add_child(toggle_row)

	var cam_toggle_btn := _create_small_pill_button("CAM [V / R3]")
	cam_toggle_btn.pressed.connect(func() -> void: camera_toggled.emit())
	toggle_row.add_child(cam_toggle_btn)

	var ps1_toggle_btn := _create_small_pill_button("PS1 RETRO [F2]")
	ps1_toggle_btn.pressed.connect(func() -> void: ps1_toggled.emit())
	toggle_row.add_child(ps1_toggle_btn)

	_refresh_weapon_buttons(1)
	_refresh_weapon_buttons(2)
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

	for opt in WEAPON_OPTIONS:
		var wid: String = str(opt["id"])
		var btn := Button.new()
		btn.text = str(opt["label"])
		btn.custom_minimum_size = Vector2(88, 30)
		btn.add_theme_font_size_override("font_size", 12)
		btn.tooltip_text = str(opt["tag"])
		btn.pressed.connect(func() -> void: _on_weapon_button_pressed(player_id, wid))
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
		if selected:
			btn.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
			btn.add_theme_stylebox_override("normal", _make_panel_style(accent, COLOR_GOLD_BRIGHT, 2, 6))
			btn.add_theme_stylebox_override("hover", _make_panel_style(accent.lightened(0.14), COLOR_GOLD_BRIGHT, 2, 6))
			btn.add_theme_stylebox_override("pressed", _make_panel_style(accent.darkened(0.12), COLOR_GOLD, 2, 6))
			btn.add_theme_stylebox_override("focus", _make_panel_style(accent, COLOR_GOLD_BRIGHT, 2, 6))
		else:
			btn.add_theme_color_override("font_color", COLOR_IVORY)
			btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_LACQUER_SOFT, COLOR_GOLD_DIM, 1, 6))
			btn.add_theme_stylebox_override("hover", _make_panel_style(COLOR_LACQUER_SOFT.lightened(0.18), COLOR_GOLD, 1, 6))
			btn.add_theme_stylebox_override("pressed", _make_panel_style(accent.darkened(0.25), COLOR_GOLD, 1, 6))
			btn.add_theme_stylebox_override("focus", _make_panel_style(COLOR_LACQUER_SOFT, COLOR_GOLD, 1, 6))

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
	var pill_style := _make_panel_style(Color(0.06, 0.04, 0.03, 0.68), COLOR_GOLD_DIM, 1, 10)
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
	btn.custom_minimum_size = Vector2(140, 28)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_LACQUER_SOFT, COLOR_GOLD_DIM, 1, 6))
	btn.add_theme_stylebox_override("hover", _make_panel_style(COLOR_LACQUER_SOFT.lightened(0.18), COLOR_GOLD_BRIGHT, 1, 6))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(COLOR_SAFFRON.darkened(0.2), COLOR_GOLD, 1, 6))
	btn.add_theme_stylebox_override("focus", _make_panel_style(COLOR_LACQUER_SOFT, COLOR_GOLD_BRIGHT, 1, 6))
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
	var card_style := _make_panel_style(COLOR_LACQUER, COLOR_GOLD, 3, 14)
	card_style.content_margin_left = 54
	card_style.content_margin_right = 54
	card_style.content_margin_top = 34
	card_style.content_margin_bottom = 34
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
	btn_row.add_child(rematch_btn)

	var menu_btn := _create_styled_button("MAIN MENU", COLOR_CRIMSON)
	menu_btn.pressed.connect(func() -> void:
		_match_end_overlay.visible = false
		menu_requested.emit()
	)
	btn_row.add_child(menu_btn)


func _create_styled_button(text: String, bg_color: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(210, 52)
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_color_override("font_color", COLOR_IVORY)
	btn.add_theme_color_override("font_hover_color", COLOR_GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", _make_panel_style(bg_color, COLOR_GOLD, 2, 8))
	btn.add_theme_stylebox_override("hover", _make_panel_style(bg_color.lightened(0.16), COLOR_GOLD_BRIGHT, 3, 8))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(bg_color.darkened(0.18), COLOR_GOLD, 2, 8))
	btn.add_theme_stylebox_override("focus", _make_panel_style(bg_color.lightened(0.12), COLOR_GOLD_BRIGHT, 3, 8))
	return btn


func _hide_combos() -> void:
	if _p1_combo_container:
		_p1_combo_container.visible = false
	if _p2_combo_container:
		_p2_combo_container.visible = false


func _set_pip_lit(pip: Panel, lit: bool, color: Color) -> void:
	if lit:
		pip.add_theme_stylebox_override("panel", _make_panel_style(color, COLOR_GOLD_BRIGHT, 2, 9))
	else:
		pip.add_theme_stylebox_override("panel", _make_panel_style(COLOR_PIP_OFF, COLOR_GOLD_DIM, 2, 9))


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
