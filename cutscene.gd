extends Node2D

const Util = preload("res://util.gd")

# Data-driven cutscene player. A cutscene is a list of beats; each beat names a
# composition to draw and a line to say. Art is rebuilt only when the beat
# changes composition, so a run of dialogue over one image costs nothing.
#
# SPACE / click advances a beat. ESC skips the whole thing.

const INK := Color(0.05, 0.05, 0.07)
const WARM := Color(0.98, 0.86, 0.62)
const SCREEN_GREEN := Color(0.52, 0.95, 0.58)
const CYAN := Color(0.20, 0.85, 0.92)

const SCENES := {
	"intro": [
		{ "art": "room_day", "who": "MAYA", "line": "Daddy? What are you making?", "t": 3.0 },
		{ "art": "screen", "who": "DAD", "line": "A game. There's a little stick man in it. He can run, and he can jump.", "t": 4.2 },
		{ "art": "room_day", "who": "MAYA", "line": "Can he be me?", "t": 2.6 },
		{ "art": "room_day", "who": "DAD", "line": "He can be whoever you want him to be.", "t": 3.4 },
		{ "art": "drawing", "who": "MAYA", "line": "I drew us. That's you, that's me, that's mum.", "t": 4.0 },
		{ "art": "drawing", "who": "DAD", "line": "Then I'll put all of us in it. It'll be done for your birthday.", "t": 4.2 },
		{ "art": "room_night", "who": "SARA", "line": "It's two in the morning. You spend too much time at that computer.", "t": 4.4 },
		{ "art": "room_night", "who": "DAD", "line": "One more build. I promised her.", "t": 3.2 },
		{ "art": "surge", "who": "SYSTEM", "line": "! POWER SURGE DETECTED", "t": 2.2 },
		{ "art": "digitize", "who": "SYSTEM", "line": "Unhandled exception. Serialising user...", "t": 3.4 },
		{ "art": "digitize", "who": "SYSTEM", "line": "Scheduled task: HARD DRIVE CLEANUP — 20:00 remaining.", "t": 3.8 },
	],
	"ring": [
		{ "art": "room_night", "who": "SARA", "line": "You spend too much time at that computer.", "t": 3.6 },
		{ "art": "room_night", "who": "SARA", "line": "Come to bed. It'll still be there tomorrow.", "t": 3.8 },
		{ "art": "void", "who": "DAD", "line": "Tomorrow. There was supposed to be a tomorrow.", "t": 3.8 },
		{ "art": "void", "who": "SYSTEM", "line": "Folder purged: /assets_corrupt is next.", "t": 3.0 },
	],
	"drawing": [
		{ "art": "drawing", "who": "MAYA", "line": "Is this one me?", "t": 2.8 },
		{ "art": "room_day", "who": "DAD", "line": "That's you. I'm putting you in the game.", "t": 3.4 },
		{ "art": "screen", "who": "DAD", "line": "I wasn't trapped here by accident. I was building this for her.", "t": 4.4 },
		{ "art": "void", "who": "DAD", "line": "And a sword won't get me home. Only they will.", "t": 3.8 },
	],
}

var beats: Array = []
var index: int = -1
var _art_key := ""
var _art: Node2D
var _who: Label
var _line: Label
var _hint: Label
var _fade: ColorRect
var _timer: float = 0.0
var _busy: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.running = false
	beats = SCENES.get(GameState.cutscene_id, [])

	# Background must sit BELOW the art: a bare CanvasLayer defaults to layer 1,
	# which would draw over the Node2D art living on layer 0.
	var back := CanvasLayer.new()
	back.layer = -100
	add_child(back)

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.add_child(bg)

	_art = Node2D.new()
	add_child(_art)

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	# Letterbox bars, so it reads as a cutscene and not a paused level.
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0, 1)
		bar.set_anchors_and_offsets_preset(
			Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		bar.offset_bottom = 76.0 if top else 0.0
		bar.offset_top = 0.0 if top else -76.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(bar)

	_who = Label.new()
	_who.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_who.offset_top = -190
	_who.offset_left = 150
	_who.add_theme_font_size_override("font_size", 18)
	_who.add_theme_color_override("font_color", CYAN)
	layer.add_child(_who)

	_line = Label.new()
	_line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_line.offset_top = -160
	_line.offset_left = 150
	_line.offset_right = -150
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.add_theme_font_size_override("font_size", 27)
	_line.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	layer.add_child(_line)

	_hint = Label.new()
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -40
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.offset_right = -40
	_hint.text = "SPACE  next        ESC  skip"
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_color", Color(0.45, 0.50, 0.60))
	layer.add_child(_hint)

	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)

	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.6)
	tw.tween_callback(_next)


func _process(delta: float) -> void:
	if _busy or index < 0 or index >= beats.size():
		return
	_timer -= delta
	if _timer <= 0.0:
		_next()


func _next() -> void:
	index += 1
	if index >= beats.size():
		_finish()
		return

	var b: Dictionary = beats[index]
	if b["art"] != _art_key:
		_art_key = b["art"]
		_draw_art(_art_key)

	Sfx.play("glitch" if b["art"] in ["surge", "digitize"] else "ui_move")
	_who.text = b["who"]
	_line.text = b["line"]
	_line.modulate.a = 0.0
	_who.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_who, "modulate:a", 1.0, 0.2)
	tw.parallel().tween_property(_line, "modulate:a", 1.0, 0.25)
	_timer = float(b["t"])


func _finish() -> void:
	if _busy:
		return
	_busy = true
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.5)
	tw.tween_callback(func():
		if GameState.cutscene_then >= 0:
			GameState.go_to_act(GameState.cutscene_then)
		else:
			GameState.go_to_ending())


func _unhandled_input(event: InputEvent) -> void:
	if _busy:
		return
	if event.is_action_pressed("pause"):
		_finish()
	elif event.is_action_pressed("menu_ok") or event.is_action_pressed("attack"):
		_next()


# ------------------------------------------------------------------- art ----

func _draw_art(key: String) -> void:
	for c in _art.get_children():
		c.queue_free()
	match key:
		"room_day": _room(true)
		"room_night": _room(false)
		"screen": _screen()
		"drawing": _drawing()
		"surge": _surge()
		"digitize": _digitize()
		_: _void()


func _box(pos: Vector2, size: Vector2, color: Color, z: int = 0) -> Sprite2D:
	var s := Util.make_sprite(null, color, size)
	s.position = pos + size * 0.5
	s.z_index = z
	_art.add_child(s)
	return s


func _disc(pos: Vector2, r: float, color: Color, z: int = 0) -> Sprite2D:
	var src := clampi(int(r), 10, 72)
	var s := Sprite2D.new()
	s.texture = Util.circle_texture(color, src)
	s.scale = Vector2.ONE * (r / float(src))
	s.position = pos
	s.z_index = z
	_art.add_child(s)
	return s


# The desk. Warm and occupied by day, blue and alone by night.
func _room(day: bool) -> void:
	var wall := Color(0.16, 0.14, 0.18) if day else Color(0.07, 0.07, 0.11)
	_box(Vector2(0, 0), Vector2(1280, 560), wall, -10)

	_box(Vector2(300, 420), Vector2(680, 26), Color(0.34, 0.25, 0.18), 1)   # desk
	_box(Vector2(470, 250), Vector2(280, 170), Color(0.10, 0.10, 0.13), 2)  # monitor
	_box(Vector2(482, 262), Vector2(256, 146), SCREEN_GREEN if day else Color(0.14, 0.35, 0.52), 3)
	_box(Vector2(590, 420), Vector2(44, 22), Color(0.14, 0.14, 0.17), 2)    # stand

	# The game on the monitor: a tiny stick man on a grid.
	if day:
		for i in range(4):
			_limb(Vector2(500, 350 + i * 14), Vector2(720, 350 + i * 14),
				Color(0.10, 0.55, 0.20, 0.5), 1.5, 4)
		var g := Vector2(610, 330)
		_disc(g + Vector2(0, -20), 8.0, Color(0.06, 0.30, 0.10), 5)
		_limb(g + Vector2(0, -12), g + Vector2(0, 6), Color(0.06, 0.30, 0.10), 3.0, 5)
		_limb(g + Vector2(0, 6), g + Vector2(-9, 20), Color(0.06, 0.30, 0.10), 3.0, 5)
		_limb(g + Vector2(0, 6), g + Vector2(10, 19), Color(0.06, 0.30, 0.10), 3.0, 5)

	_person(Vector2(856, 430), 150.0, Color(0.24, 0.28, 0.38), Color(0.92, 0.76, 0.60))
	if day:
		_person(Vector2(972, 430), 104.0, Color(0.88, 0.36, 0.54), Color(0.94, 0.79, 0.64))
	else:
		# Rain on the window behind him.
		for i in range(70):
			var x := randf_range(60.0, 380.0)
			var y := randf_range(80.0, 400.0)
			var l := Line2D.new()
			l.points = PackedVector2Array([Vector2(x, y), Vector2(x - 6.0, y + 22.0)])
			l.width = 1.5
			l.default_color = Color(0.5, 0.65, 0.85, 0.35)
			l.z_index = 0
			_art.add_child(l)


# A simple figure: head, torso, arms, legs. `base` is the feet.
func _person(base: Vector2, h: float, cloth: Color, skin: Color) -> void:
	var hip := base + Vector2(0, -h * 0.42)
	var neck := base + Vector2(0, -h * 0.80)
	_limb(hip, base + Vector2(-h * 0.11, 0), cloth, h * 0.075, 2)
	_limb(hip, base + Vector2(h * 0.11, 0), cloth, h * 0.075, 2)
	_limb(hip, neck, cloth, h * 0.16, 2)
	_limb(neck + Vector2(0, h * 0.04), neck + Vector2(-h * 0.16, h * 0.22), cloth, h * 0.06, 2)
	_limb(neck + Vector2(0, h * 0.04), neck + Vector2(h * 0.16, h * 0.22), cloth, h * 0.06, 2)
	_disc(neck + Vector2(0, -h * 0.11), h * 0.13, skin, 3)


func _limb(a: Vector2, b: Vector2, color: Color, w: float, z: int) -> void:
	var l := Line2D.new()
	l.points = PackedVector2Array([a, b])
	l.width = w
	l.default_color = color
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	l.z_index = z
	_art.add_child(l)


# Close on the monitor: the game he is building, running.
func _screen() -> void:
	_box(Vector2(0, 0), Vector2(1280, 560), Color(0.05, 0.05, 0.07), -10)
	_box(Vector2(200, 90), Vector2(880, 400), Color(0.09, 0.09, 0.12), 0)
	_box(Vector2(220, 110), Vector2(840, 360), Color(0.02, 0.02, 0.03), 1)

	for i in range(9):
		var l := Line2D.new()
		var y := 330.0 + i * 18.0
		l.points = PackedVector2Array([Vector2(230, y), Vector2(1050, y)])
		l.width = 1.5
		l.default_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.30)
		l.z_index = 2
		_art.add_child(l)

	# The stickman on screen, mid-jump.
	var c := Vector2(640, 300)
	_disc(c + Vector2(0, -40), 16.0, Color(1, 1, 1), 4)
	for seg in [[Vector2(0, -24), Vector2(0, 14)], [Vector2(0, -12), Vector2(-24, 4)],
			[Vector2(0, -12), Vector2(24, -2)], [Vector2(0, 14), Vector2(-18, 46)],
			[Vector2(0, 14), Vector2(20, 42)]]:
		var l := Line2D.new()
		l.points = PackedVector2Array([c + seg[0], c + seg[1]])
		l.width = 6.0
		l.default_color = Color(1, 1, 1)
		l.z_index = 4
		_art.add_child(l)


# Her drawing: three stick figures, a sun, a strip of grass.
func _drawing() -> void:
	_box(Vector2(0, 0), Vector2(1280, 560), Color(0.12, 0.11, 0.14), -10)
	_box(Vector2(300, 70), Vector2(680, 430), Color(0.97, 0.95, 0.88), 0)
	_disc(Vector2(880, 170), 46.0, Color(0.99, 0.85, 0.30), 1)
	_box(Vector2(320, 430), Vector2(640, 50), Color(0.55, 0.82, 0.45), 1)

	var people := [
		{ "x": 470.0, "h": 150.0, "c": Color(0.25, 0.45, 0.85) },
		{ "x": 640.0, "h": 100.0, "c": Color(0.90, 0.40, 0.55) },
		{ "x": 790.0, "h": 145.0, "c": Color(0.35, 0.65, 0.35) },
	]
	for p in people:
		var base := Vector2(p["x"], 430.0)
		var top := base + Vector2(0, -p["h"])
		_disc(top + Vector2(0, -22), 24.0, p["c"], 2)
		for seg in [[Vector2(0, 0), Vector2(0, -p["h"])],
				[Vector2(0, -p["h"] * 0.62), Vector2(-42, -p["h"] * 0.42)],
				[Vector2(0, -p["h"] * 0.62), Vector2(42, -p["h"] * 0.42)],
				[Vector2(0, 0), Vector2(-30, 0)], [Vector2(0, 0), Vector2(30, 0)]]:
			var l := Line2D.new()
			l.points = PackedVector2Array([base + seg[0], base + seg[1]])
			l.width = 7.0
			l.default_color = p["c"]
			l.z_index = 2
			_art.add_child(l)


func _surge() -> void:
	_box(Vector2(0, 0), Vector2(1280, 560), Color(0.90, 0.92, 1.0), -10)
	var bolt := Line2D.new()
	bolt.points = PackedVector2Array([Vector2(620, 20), Vector2(560, 200), Vector2(660, 220),
		Vector2(580, 430), Vector2(700, 250), Vector2(620, 236)])
	bolt.width = 10.0
	bolt.default_color = Color(0.20, 0.22, 0.35)
	_art.add_child(bolt)


# The moment of digitisation: the grid takes him.
func _digitize() -> void:
	_box(Vector2(0, 0), Vector2(1280, 560), Color(0.02, 0.02, 0.03), -10)
	for i in range(14):
		var l := Line2D.new()
		var y := 300.0 + pow(float(i) / 13.0, 2.1) * 320.0
		l.points = PackedVector2Array([Vector2(-40, y), Vector2(1320, y)])
		l.width = 2.0
		l.default_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.45)
		_art.add_child(l)

	var c := Vector2(640, 250)
	_disc(c + Vector2(0, -46), 20.0, Color(1, 1, 1), 3)
	for seg in [[Vector2(0, -28), Vector2(0, 18)], [Vector2(0, -14), Vector2(-30, 2)],
			[Vector2(0, -14), Vector2(30, 2)], [Vector2(0, 18), Vector2(-22, 58)],
			[Vector2(0, 18), Vector2(24, 56)]]:
		var l := Line2D.new()
		l.points = PackedVector2Array([c + seg[0], c + seg[1]])
		l.width = 7.0
		l.default_color = Color(1, 1, 1)
		l.z_index = 3
		_art.add_child(l)

	# He is coming apart into pixels.
	for i in range(90):
		_box(Vector2(randf_range(430.0, 860.0), randf_range(120.0, 420.0)),
			Vector2(randf_range(4.0, 12.0), randf_range(4.0, 12.0)),
			Color(CYAN.r, CYAN.g, CYAN.b, randf_range(0.2, 0.8)), 2)


func _void() -> void:
	_box(Vector2(0, 0), Vector2(1280, 560), Color(0.02, 0.02, 0.03), -10)
	for i in range(10):
		var l := Line2D.new()
		var y := 340.0 + pow(float(i) / 9.0, 2.1) * 260.0
		l.points = PackedVector2Array([Vector2(-40, y), Vector2(1320, y)])
		l.width = 2.0
		l.default_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.18)
		_art.add_child(l)
