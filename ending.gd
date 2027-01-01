extends Node2D

const Util = preload("res://util.gd")

# The ending: the compile light, then the room. Runs as a timed sequence of
# beats rather than a cutscene file, so it stays editable in one place.

var _label: Label
var _sub: Label
var _white: ColorRect
var _room: Control
var _step: int = 0
var _done: bool = false

const BEATS := [
	{ "t": 1.6, "text": "Compiling...", "sub": "" },
	{ "t": 1.4, "text": "Linking memories...", "sub": "3 of 3 recovered" },
	{ "t": 2.0, "text": "COMPILATION SUCCESSFUL", "sub": "" },
	{ "t": 2.6, "text": "", "sub": "" },
]


func _ready() -> void:
	GameState.running = false

	var layer := CanvasLayer.new()
	add_child(layer)

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)

	_label = _make_label(layer, 46, Color(0.55, 0.98, 0.60), -40)
	_sub = _make_label(layer, 22, Color(0.62, 0.68, 0.78), 30)

	_white = ColorRect.new()
	_white.color = Color(1, 1, 1, 0)
	_white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_white)

	_build_room(layer)
	_advance()


func _make_label(layer: CanvasLayer, size: int, color: Color, y: float) -> Label:
	var l := Label.new()
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	l.offset_left = -600
	l.offset_right = 600
	l.offset_top = 320 + y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.modulate.a = 0.0
	layer.add_child(l)
	return l


# The last beat: a desk, a monitor, a man, and his daughter.
func _build_room(layer: CanvasLayer) -> void:
	_room = Control.new()
	_room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room.modulate.a = 0.0
	layer.add_child(_room)

	var c := Control.new()
	c.position = Vector2(340, 210)
	_room.add_child(c)

	_box(c, Vector2(0, 250), Vector2(600, 26), Color(0.32, 0.24, 0.18))     # desk
	_box(c, Vector2(150, 90), Vector2(260, 160), Color(0.10, 0.10, 0.12))   # monitor
	_box(c, Vector2(162, 102), Vector2(236, 136), Color(0.10, 0.35, 0.16))  # screen
	_box(c, Vector2(258, 250), Vector2(44, 26), Color(0.14, 0.14, 0.16))    # stand

	var screen_text := Label.new()
	screen_text.position = Vector2(170, 150)
	screen_text.size = Vector2(220, 40)
	screen_text.text = "Compilation\nSuccessful"
	screen_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen_text.add_theme_font_size_override("font_size", 20)
	screen_text.add_theme_color_override("font_color", Color(0.55, 0.98, 0.60))
	c.add_child(screen_text)

	# The man, seated. The daughter, running in.
	_box(c, Vector2(470, 150), Vector2(46, 100), Color(0.20, 0.22, 0.30))
	_circle(c, Vector2(493, 132), 26.0, Color(0.92, 0.76, 0.60))
	_box(c, Vector2(600, 196), Vector2(34, 60), Color(0.85, 0.35, 0.52))
	_circle(c, Vector2(617, 182), 19.0, Color(0.94, 0.79, 0.64))

	var line := Label.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_top = -130
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.text = "\"Daddy?\""
	line.add_theme_font_size_override("font_size", 30)
	line.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	_room.add_child(line)

	var hint := Label.new()
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -70
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "Any key to return to the boot sector"
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.55, 0.60, 0.70))
	_room.add_child(hint)


func _box(parent: Control, pos: Vector2, size: Vector2, color: Color) -> void:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _circle(parent: Control, at: Vector2, radius: float, color: Color) -> void:
	var t := TextureRect.new()
	t.texture = Util.circle_texture(color, 24)
	t.position = at - Vector2(radius, radius)
	t.size = Vector2(radius * 2.0, radius * 2.0)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)


func _advance() -> void:
	if _step >= BEATS.size():
		_finale()
		return
	var b: Dictionary = BEATS[_step]
	_step += 1

	_label.text = b["text"]
	_sub.text = b["sub"]
	var tw := create_tween()
	tw.tween_property(_label, "modulate:a", 1.0, 0.35)
	tw.parallel().tween_property(_sub, "modulate:a", 1.0, 0.35)
	tw.tween_interval(b["t"])
	tw.tween_property(_label, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(_sub, "modulate:a", 0.0, 0.3)
	tw.tween_callback(_advance)


func _finale() -> void:
	# White out on the jump into the compile light, then fade up on the room.
	var tw := create_tween()
	tw.tween_property(_white, "color:a", 1.0, 0.7)
	tw.tween_interval(0.5)
	tw.tween_property(_room, "modulate:a", 1.0, 0.8)
	tw.parallel().tween_property(_white, "color:a", 0.0, 1.2)
	tw.tween_callback(func(): _done = true)


func _unhandled_input(event: InputEvent) -> void:
	if not _done:
		return
	var pressed: bool = (event is InputEventKey and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventMouseButton and event.pressed)
	if pressed:
		GameState.start_run()
		GameState.go_to_map()
