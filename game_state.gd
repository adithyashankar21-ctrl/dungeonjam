extends Node

# Autoload. Owns the run: which act you are in, the deletion countdown that
# runs across every scene, recovered memories, and the input map.
#
# THE LAST PIXEL — a digitised developer trapped in his own unfinished build.
# The whole game is one 20-minute countdown; the acts are just three stretches
# of it, so the timer lives here rather than in any scene.

const SAVE_PATH := "user://progress.txt"
const ACT_COUNT := 3
const RUN_SECONDS := 1200.0        # 20 minutes until Hard Drive Cleanup completes

const ACT_NAMES := ["THE CODE CEMETERY", "THE SHATTERED SERVER", "THE RECYCLE BIN CORE"]
const ACT_PATHS := ["C:/dev/lastpixel/_scrap", "C:/dev/lastpixel/assets_corrupt", "C:/$RECYCLE.BIN/core"]

# What the act ends on: the memory recovered, and the line it triggers.
const MEMORIES := [
	{
		"name": "WEDDING RING",
		"line": "\"You spend too much time at that computer.\"",
		"after": "You are not a program. You have a wife.",
	},
	{
		"name": "CRAYON DRAWING",
		"line": "\"Daddy, is this us?\"",
		"after": "You were building this game for her.",
	},
	{
		"name": "THE WAY HOME",
		"line": "\"Come back to us.\"",
		"after": "Compile. Export. Go home.",
	},
]

var current_act: int = 0
var acts_unlocked: int = 1
var memories: int = 0
var time_left: float = RUN_SECONDS
var running: bool = false
var seen_intro: bool = false
var cutscene_id: String = ""
var cutscene_then: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_actions()
	load_progress()


func _process(delta: float) -> void:
	# The countdown only advances during play, and it does not pause with the
	# tree — but it does stop when a scene explicitly clears `running`.
	if running and not get_tree().paused:
		time_left = maxf(time_left - delta, 0.0)


func deletion_percent() -> float:
	return clampf(1.0 - time_left / RUN_SECONDS, 0.0, 1.0)


func clock_text() -> String:
	var s := int(ceil(time_left))
	return "%02d:%02d" % [s / 60, s % 60]


# ------------------------------------------------------------------ input ----

func _register_actions() -> void:
	_action("move_left", [KEY_A, KEY_LEFT], [], [])
	_action("move_right", [KEY_D, KEY_RIGHT], [], [])
	_action("jump", [KEY_SPACE, KEY_W, KEY_UP], [JOY_BUTTON_A], [])
	_action("attack", [KEY_J], [JOY_BUTTON_X], [MOUSE_BUTTON_LEFT])
	_action("dash", [KEY_SHIFT], [JOY_BUTTON_LEFT_SHOULDER], [])
	_action("recall", [KEY_E], [JOY_BUTTON_Y], [])
	_action("throw", [KEY_Q], [JOY_BUTTON_B], [MOUSE_BUTTON_RIGHT])
	_action("pause", [KEY_ESCAPE], [JOY_BUTTON_START], [])
	_action("menu_up", [KEY_W, KEY_UP], [JOY_BUTTON_DPAD_UP], [])
	_action("menu_down", [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], [])
	_action("menu_ok", [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_A], [])


func _action(name: String, keys: Array, pads: Array, mice: Array) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(name, ev)
	for b in pads:
		var pe := InputEventJoypadButton.new()
		pe.button_index = b
		InputMap.action_add_event(name, pe)
	for m in mice:
		var me := InputEventMouseButton.new()
		me.button_index = m
		InputMap.action_add_event(name, me)


# ------------------------------------------------------------------- flow ----

func start_run() -> void:
	seen_intro = false
	memories = 0
	time_left = RUN_SECONDS
	current_act = 0
	running = false


func go_to_map() -> void:
	running = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://map.tscn")


# `then_act` is the act to enter afterwards, or -1 to run the ending.
func go_to_cutscene(id: String, then_act: int) -> void:
	cutscene_id = id
	cutscene_then = then_act
	running = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://cutscene.tscn")


func go_to_act(act: int) -> void:
	current_act = clampi(act, 0, ACT_COUNT - 1)
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main.tscn")


func go_to_ending() -> void:
	running = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://ending.tscn")


func complete_act(act: int) -> void:
	memories = maxi(memories, act + 1)
	acts_unlocked = maxi(acts_unlocked, mini(act + 2, ACT_COUNT))
	save_progress()


# ------------------------------------------------------------------- save ----

func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	acts_unlocked = clampi(int(f.get_as_text().strip_edges()), 1, ACT_COUNT)


func save_progress() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(str(acts_unlocked))
