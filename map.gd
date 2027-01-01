extends Node2D

const Util = preload("res://util.gd")
const Figure = preload("res://figure.gd")

# Title screen. PLAY starts a fresh run from the intro; CONTINUE drops you at
# the furthest act you reached; EXIT quits. Styled as the dying project's own
# boot screen, so it sits in the same world as Act 1.

const CYAN := Color(0.20, 0.85, 0.92)
const TEXT := Color(0.94, 0.96, 1.0)
const DIM := Color(0.45, 0.50, 0.60)

var items: Array = []
var index: int = 0

var _hero: Node2D
var _status: Label
var _boot: Label
var _t: float = 0.0
var _busy: bool = false


func _ready() -> void:
	add_to_group("map")
	GameState.running = false

	_build_bg()
	_build_title()
	_build_menu()
	_build_hero()
	index = 0 if GameState.acts_unlocked <= 1 else 1
	_refresh()


# ------------------------------------------------------------------ build ----

func _build_bg() -> void:
	var back := CanvasLayer.new()
	back.layer = -100
	add_child(back)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.035)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.add_child(bg)

	# The same perspective floor the hero is trapped on.
	var grid := Node2D.new()
	grid.z_index = -40
	add_child(grid)
	for i in range(16):
		var f := float(i) / 15.0
		var y := 470.0 + pow(f, 2.2) * 320.0
		var l := Line2D.new()
		l.points = PackedVector2Array([Vector2(-60, y), Vector2(1340, y)])
		l.width = 2.0
		l.default_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.22 * (1.0 - f * 0.6))
		grid.add_child(l)
	var x := -60.0
	while x < 1340.0:
		var l := Line2D.new()
		l.points = PackedVector2Array([Vector2(x, 470.0), Vector2(x, 790.0)])
		l.width = 2.0
		l.default_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.16)
		grid.add_child(l)
		x += 110.0


func _build_title() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	_boot = _text(root, "> booting C:/dev/lastpixel ...", 90, 16, DIM)
	_text(root, "THE LAST PIXEL", 130, 74, TEXT)
	_text(root, "20 minutes until this project is deleted", 216, 19, CYAN)

	_status = _text(root, "", 640, 17, DIM)


func _text(parent: Control, s: String, top: float, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = top
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _build_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var defs := [
		{ "id": "play", "label": "PLAY", "note": "start from the beginning" },
		{ "id": "continue", "label": "CONTINUE", "note": "resume at your furthest act" },
		{ "id": "exit", "label": "EXIT", "note": "close the program" },
	]

	for i in defs.size():
		var y := 330.0 + i * 74.0
		var row := Control.new()
		row.position = Vector2(440, y)
		row.size = Vector2(400, 60)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		root.add_child(row)

		var caret := Label.new()
		caret.text = ">"
		caret.position = Vector2(-40, 4)
		caret.add_theme_font_size_override("font_size", 34)
		caret.add_theme_color_override("font_color", CYAN)
		row.add_child(caret)

		var label := Label.new()
		label.text = defs[i]["label"]
		label.position = Vector2(0, 0)
		label.add_theme_font_size_override("font_size", 38)
		row.add_child(label)

		var note := Label.new()
		note.text = defs[i]["note"]
		note.position = Vector2(275, 16)
		note.add_theme_font_size_override("font_size", 15)
		note.add_theme_color_override("font_color", DIM)
		row.add_child(note)

		row.gui_input.connect(_on_row_input.bind(i))
		row.mouse_entered.connect(_on_row_hover.bind(i))

		items.append({ "id": defs[i]["id"], "caret": caret, "label": label, "note": note })


func _build_hero() -> void:
	_hero = Figure.new()
	_hero.setup("hero")
	_hero.scale = Vector2.ONE * 1.5
	_hero.position = Vector2(1020, 432)
	add_child(_hero)


# ----------------------------------------------------------------- state ----

func _enabled(i: int) -> bool:
	if items[i]["id"] == "continue":
		return GameState.acts_unlocked > 1
	return true


func _refresh() -> void:
	for i in items.size():
		var sel := i == index
		var on := _enabled(i)
		items[i]["caret"].visible = sel
		items[i]["label"].add_theme_color_override("font_color",
			(CYAN if sel else TEXT) if on else Color(0.30, 0.33, 0.40))
		items[i]["note"].visible = sel and on

	if items[index]["id"] == "continue" and not _enabled(index):
		_status.text = "No saved run yet — choose PLAY."
	else:
		_status.text = "W / S to choose     SPACE or ENTER to confirm"


func _move(step: int) -> void:
	index = wrapi(index + step, 0, items.size())
	Sfx.play("ui_move")
	_refresh()


func _confirm() -> void:
	if _busy:
		return
	if not _enabled(index):
		Sfx.play("ui_deny")
		return

	Sfx.play("ui_select")
	_busy = true
	match items[index]["id"]:
		"play":
			GameState.start_run()
			GameState.seen_intro = true
			GameState.go_to_cutscene("intro", 0)
		"continue":
			GameState.time_left = GameState.RUN_SECONDS
			GameState.memories = GameState.acts_unlocked - 1
			GameState.go_to_act(GameState.acts_unlocked - 1)
		"exit":
			get_tree().quit()


func _process(delta: float) -> void:
	_t += delta
	if _hero != null:
		_hero.animate("idle", 0.0)
	if _boot != null:
		# A blinking cursor on the boot line.
		_boot.text = "> booting C:/dev/lastpixel ..." + ("_" if fmod(_t, 1.0) < 0.5 else "")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu_down"):
		_move(1)
	elif event.is_action_pressed("menu_up"):
		_move(-1)
	elif event.is_action_pressed("menu_ok"):
		_confirm()
	elif event.is_action_pressed("pause"):
		get_tree().quit()


func _on_row_hover(i: int) -> void:
	if i != index:
		index = i
		Sfx.play("ui_move")
		_refresh()


func _on_row_input(event: InputEvent, i: int) -> void:
	if (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventScreenTouch and event.pressed):
		index = i
		_refresh()
		_confirm()
