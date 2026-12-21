class_name PS1Overlay
extends CanvasLayer

const SHADER_PATH := "res://shaders/ps1_retro.gdshader"

@export var start_enabled: bool = true

var _enabled: bool = true
var _rect: ColorRect
var _material: ShaderMaterial


func _init() -> void:
	layer = 1


func _ready() -> void:
	layer = 1
	_enabled = start_enabled

	_rect = ColorRect.new()
	_rect.name = "PS1PostProcessRect"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shader: Shader = load(SHADER_PATH)
	if shader != null:
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter("enabled", _enabled)
		_rect.material = _material
	else:
		push_warning("PS1Overlay: Could not load shader at %s" % SHADER_PATH)

	add_child(_rect)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_F2:
			toggle_ps1()
			get_viewport().set_input_as_handled()


func toggle_ps1() -> bool:
	set_ps1_enabled(not _enabled)
	return _enabled


func set_ps1_enabled(val: bool) -> void:
	_enabled = val
	if _material != null:
		_material.set_shader_parameter("enabled", _enabled)
	if _rect != null:
		_rect.visible = true
