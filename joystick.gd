extends Control

const RADIUS := 105.0
const DEAD_ZONE := 0.14

# Floating thumbstick confined to the LEFT half of the screen, so the jump and
# attack buttons on the right stay reachable. Works with the mouse on desktop
# because project.godot enables emulate_touch_from_mouse.

var value := Vector2.ZERO

var _touch_index: int = -1
var _origin := Vector2.ZERO
var _base: Control
var _knob: Control


func _ready() -> void:
	add_to_group("joystick")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_base = _ring(RADIUS, Color(1, 1, 1, 0.13))
	_knob = _ring(RADIUS * 0.42, Color(1, 1, 1, 0.28))
	add_child(_base)
	add_child(_knob)
	_show(false)


func _ring(radius: float, color: Color) -> Control:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(radius))

	var p := Panel.new()
	p.add_theme_stylebox_override("panel", box)
	p.size = Vector2(radius * 2.0, radius * 2.0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _show(v: bool) -> void:
	_base.visible = v
	_knob.visible = v


func release() -> void:
	_touch_index = -1
	value = Vector2.ZERO
	_show(false)


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1:
			# Right half belongs to the action buttons.
			if event.position.x > size.x * 0.5:
				return
			_touch_index = event.index
			_origin = event.position
			_base.position = _origin - _base.size * 0.5
			_knob.position = _origin - _knob.size * 0.5
			_show(true)
		elif not event.pressed and event.index == _touch_index:
			release()

	elif event is InputEventScreenDrag and event.index == _touch_index:
		var delta: Vector2 = event.position - _origin
		var clamped: Vector2 = delta.limit_length(RADIUS)
		_knob.position = _origin + clamped - _knob.size * 0.5
		var v: Vector2 = clamped / RADIUS
		value = Vector2.ZERO if v.length() < DEAD_ZONE else v
