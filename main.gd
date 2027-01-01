extends Node2D

const Util = preload("res://util.gd")

# One scene runs all three acts of THE LAST PIXEL. GameState.current_act picks
# the theme, the layout rules and the hostiles; the deletion countdown runs
# underneath all of it.
#
#   Act 1  THE CODE CEMETERY    black void, cyan wireframe grid, white outline
#                               boxes, Glitch Bugs. Ends on the wedding ring.
#   Act 2  THE SHATTERED SERVER corrupted folders, glitch blocks, vertical
#                               platforming, Humanoid Shadows. Ends on the
#                               crayon drawing.
#   Act 3  THE RECYCLE BIN CORE arena walled in dissolving static, the System
#                               Purge Sentinel, and the way home.

@export_group("Textures")
@export var player_texture: Texture2D
@export var pickup_texture: Texture2D

@export_group("Audio")
@export var sfx_swing: AudioStream
@export var sfx_jump: AudioStream
@export var sfx_hit: AudioStream
@export var sfx_death: AudioStream
@export var sfx_hurt: AudioStream
@export var sfx_pickup: AudioStream
@export var music: AudioStream

const GROUND_Y := 560.0
const BOTTOM_Y := 1500.0
const KILL_Y := 1300.0

# Per-act look and layout.
const THEMES := [
	{
		"sky": Color(0.02, 0.02, 0.03), "grid": Color(0.10, 0.85, 0.92, 0.55),
		"ground": Color(0.03, 0.03, 0.05), "edge": Color(1, 1, 1, 0.92),
		"platform": Color(0.04, 0.04, 0.06), "accent": Color(1, 1, 1, 0.9),
		"length": 5200.0, "mix": [["bug", 9], ["wisp", 4]], "count": 13, "platforms": 14,
	},
	{
		"sky": Color(0.03, 0.04, 0.12), "grid": Color(0.35, 0.30, 0.85, 0.30),
		"ground": Color(0.07, 0.08, 0.18), "edge": Color(0.55, 0.45, 0.95, 0.85),
		"platform": Color(0.95, 0.72, 0.20), "accent": Color(0.40, 0.95, 0.75),
		"length": 6200.0, "mix": [["shadow", 8], ["wisp", 5], ["bug", 3]], "count": 16, "platforms": 22,
	},
	{
		"sky": Color(0.04, 0.03, 0.04), "grid": Color(0.85, 0.85, 0.90, 0.16),
		"ground": Color(0.09, 0.08, 0.09), "edge": Color(0.92, 0.18, 0.20, 0.9),
		"platform": Color(0.14, 0.12, 0.14), "accent": Color(0.95, 0.25, 0.25),
		"length": 1900.0, "mix": [["shadow", 2], ["wisp", 3]], "count": 5, "platforms": 5,
	},
]

enum State { PLAY, DEAD, CLEARED, PAUSED }

var state: int = State.PLAY
var act: int = 0
var theme: Dictionary = {}
var player: CharacterBody2D
var hud: CanvasLayer
var stage_length: float = 0.0
var purged: int = 0
var boss: Node = null
var memory_taken: bool = false

var _rng := RandomNumberGenerator.new()
var _sfx: Dictionary = {}
var _shake_amount: float = 0.0
var _bg_layers: Array = []
var _static_edges: Array = []
var _static_t: float = 0.0


func _ready() -> void:
	add_to_group("main")
	process_mode = Node.PROCESS_MODE_ALWAYS

	act = GameState.current_act
	theme = THEMES[act]
	stage_length = theme["length"]
	_rng.seed = hash("lastpixel-act-%d" % act)

	_build_audio()
	_build_sky()
	_build_grid()
	_build_ground()
	_build_platforms()
	_build_player()
	_build_hud()
	_populate()

	if act == 2:
		_build_arena()
	else:
		_build_memory(stage_length - 340.0)

	GameState.running = true
	hud.banner("ACT %d" % (act + 1))
	hud.subtitle(_opening_line(), 5.0)


func _opening_line() -> String:
	match act:
		0: return "Hard drive cleanup started. This project deletes in 20 minutes."
		1: return "The asset folders are corrupting. Something in here is eating memories."
	return "The firewall is all that is left. Everything else is already gone."


# ---------------------------------------------------------------- scenery ----

func _build_sky() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -100
	add_child(layer)
	var rect := ColorRect.new()
	rect.color = theme["sky"]
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)


# The perspective floor grid from the reference: lines converging toward a
# vanishing point, plus flat horizontal rules.
func _build_grid() -> void:
	# World space, drawn ON TOP of the floor fill so the floor *is* the grid.
	# Horizontal rules bunch up toward the ground line, which is what reads as
	# perspective; the verticals stay vertical so they scroll correctly.
	var holder := Node2D.new()
	holder.z_index = -7
	add_child(holder)

	var col: Color = theme["grid"]
	var depth := BOTTOM_Y - GROUND_Y

	for r in range(1, 22):
		var f := float(r) / 21.0
		var y := GROUND_Y + pow(f, 2.3) * depth
		var fade := col
		fade.a = col.a * (1.0 - f * 0.55)
		var l := Line2D.new()
		l.points = PackedVector2Array([Vector2(-400.0, y), Vector2(stage_length + 400.0, y)])
		l.width = 2.0
		l.default_color = fade
		holder.add_child(l)

	var x := -400.0
	while x < stage_length + 400.0:
		var l := Line2D.new()
		l.points = PackedVector2Array([Vector2(x, GROUND_Y), Vector2(x, BOTTOM_Y)])
		l.width = 2.0
		l.default_color = col
		holder.add_child(l)
		x += 150.0

	if act == 1:
		_build_glitch_field()
	if act == 2:
		_build_static_edges()


# Act 2: drifting blocks of corrupted colour.
func _build_glitch_field() -> void:
	var holder := Node2D.new()
	holder.z_index = -40
	add_child(holder)
	var palette := [Color(0.20, 0.95, 0.75), Color(0.55, 0.30, 0.95),
		Color(0.95, 0.85, 0.20), Color(0.20, 0.45, 0.95)]
	for i in range(170):
		var c: Color = palette[_rng.randi() % palette.size()]
		c.a = _rng.randf_range(0.25, 0.75)
		var s := Util.make_sprite(null, c,
			Vector2(_rng.randf_range(14.0, 90.0), _rng.randf_range(6.0, 26.0)))
		s.position = Vector2(_rng.randf_range(-400.0, stage_length + 400.0),
			_rng.randf_range(-260.0, GROUND_Y - 40.0))
		holder.add_child(s)
	_bg_layers.append({ "node": holder, "factor": 0.75 })


# Act 3: the screen edges dissolving into white noise.
func _build_static_edges() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -60
	add_child(layer)
	for side in 4:
		var holder := Control.new()
		holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(holder)
		for i in range(90):
			var r := ColorRect.new()
			r.color = Color(1, 1, 1, _rng.randf_range(0.10, 0.55))
			r.size = Vector2(_rng.randf_range(4.0, 26.0), _rng.randf_range(3.0, 12.0))
			holder.add_child(r)
			_static_edges.append({ "node": r, "side": side })


func _build_ground() -> void:
	var pts := PackedVector2Array([
		Vector2(-400.0, GROUND_Y), Vector2(stage_length + 400.0, GROUND_Y),
		Vector2(stage_length + 400.0, BOTTOM_Y), Vector2(-400.0, BOTTOM_Y)])

	var body := StaticBody2D.new()
	var col := CollisionPolygon2D.new()
	col.polygon = pts
	body.add_child(col)
	add_child(body)

	Util.polygon(pts, theme["ground"], self).z_index = -8
	var line := Line2D.new()
	line.points = PackedVector2Array([Vector2(-400.0, GROUND_Y), Vector2(stage_length + 400.0, GROUND_Y)])
	line.width = 3.0
	line.default_color = theme["edge"]
	line.z_index = -6
	add_child(line)

	_wall(-420.0)
	_wall(stage_length + 400.0)


func _wall(x: float) -> void:
	var body := StaticBody2D.new()
	var col := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(60.0, 2600.0)
	col.shape = r
	body.add_child(col)
	body.position = Vector2(x, GROUND_Y - 900.0)
	add_child(body)


# Wireframe boxes in Act 1, folder-yellow slabs in Act 2, dark ledges in Act 3.
func _build_platforms() -> void:
	# Act 3 is a boss arena, not a traversal level. Lane-spread platforms packed
	# a pile of slabs into the middle of a short stage, right where the fight
	# happens. Two flanking ledges instead: somewhere to dodge to, centre clear.
	if act == 2:
		_platform(300.0, GROUND_Y - 210.0, 260.0)
		_platform(1340.0, GROUND_Y - 210.0, 260.0)
		_platform(820.0, GROUND_Y - 340.0, 200.0)
		return

	# One platform per lane instead of random placement across the whole level.
	# Purely random x values clumped into a slab pile in the middle and left the
	# rest of the run empty; lanes guarantee an even spread with local jitter.
	var count: int = theme["platforms"]
	var usable := stage_length - 1100.0
	var lane := usable / float(count)
	for i in range(count):
		var x := 700.0 + lane * i + _rng.randf_range(-lane * 0.22, lane * 0.22)
		var tier := i % 3
		var y := GROUND_Y - 130.0 - tier * (110.0 if act == 1 else 70.0) 			- _rng.randf_range(0.0, 40.0)
		_platform(x, y, _rng.randf_range(160.0, 250.0))


func _platform(x: float, y: float, w: float) -> void:
	var h := 26.0
	var pts := PackedVector2Array([
		Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])

	var body := StaticBody2D.new()
	var col := CollisionPolygon2D.new()
	col.polygon = pts
	body.add_child(col)
	add_child(body)

	Util.polygon(pts, theme["platform"], self).z_index = -3

	var outline := Line2D.new()
	outline.points = PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
	outline.width = 2.5
	outline.default_color = theme["edge"]
	outline.z_index = -2
	add_child(outline)

	if act == 1:
		# A folder tab, so the platforms read as asset folders.
		var tab := Util.make_sprite(null, theme["platform"], Vector2(w * 0.32, 10.0))
		tab.position = Vector2(x + w * 0.20, y - 5.0)
		tab.z_index = -3
		add_child(tab)


func _build_arena() -> void:
	# Act 3 is a closed arena: no exit until the Sentinel falls.
	boss = load("res://enemy.gd").new()
	boss.setup("sentinel", 0, null, 2)
	boss.position = Vector2(1150.0, GROUND_Y - 200.0)
	add_child(boss)
	boss.killed.connect(_on_boss_killed)
	hud.show_boss("SYSTEM PURGE SENTINEL — FIREWALL UP   [E] RECALL")
	hud.set_boss_hp(boss.hp, boss.max_hp)
	hud.subtitle("Blades will not cut a firewall. Press E to throw what you remember.", 7.0)


# ----------------------------------------------------------------- actors ----

func _build_player() -> void:
	player = load("res://player.gd").new()
	player.texture = player_texture
	player.position = Vector2(220.0, GROUND_Y - 120.0)
	add_child(player)
	player.died.connect(_on_player_died)


func _populate() -> void:
	# Build a weighted bag from the act's mix, then deal from it, so the ratio
	# holds no matter how many bodies the act asks for.
	var bag: Array = []
	for entry in theme["mix"]:
		for n in range(entry[1]):
			bag.append(entry[0])

	for i in range(int(theme["count"])):
		var kind: String = bag[_rng.randi() % bag.size()]
		var e = load("res://enemy.gd").new()
		e.setup(kind, 0, null, act)
		var x := _rng.randf_range(700.0, stage_length - 400.0)
		# Flyers hold station above the ground; walkers stand on it.
		var y := GROUND_Y - (_rng.randf_range(110.0, 330.0) if kind != "shadow" else 80.0)
		e.position = Vector2(x, y)
		add_child(e)
		e.killed.connect(_on_enemy_killed)


# The act's memory: a glowing pickup that ends the act when collected.
func _build_memory(x: float) -> void:
	var holder := Area2D.new()
	holder.position = Vector2(x, GROUND_Y - 120.0)
	var shape := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 46.0
	shape.shape = c
	holder.add_child(shape)
	holder.body_entered.connect(_on_memory_touched)
	add_child(holder)

	var glow := Util.make_sprite(null, Color(1.0, 0.82, 0.30, 0.22), Vector2(150, 150))
	glow.z_index = 3
	holder.add_child(glow)
	var ring := Util.make_sprite(null, Color(1.0, 0.78, 0.20), Vector2(52, 52))
	ring.z_index = 4
	holder.add_child(ring)
	var hole := Util.make_sprite(null, theme["sky"], Vector2(26, 26))
	hole.z_index = 5
	holder.add_child(hole)

	var tw := create_tween().set_loops()
	tw.tween_property(holder, "position:y", holder.position.y - 16.0, 1.1).set_trans(Tween.TRANS_SINE)
	tw.tween_property(holder, "position:y", holder.position.y, 1.1).set_trans(Tween.TRANS_SINE)


func _build_hud() -> void:
	hud = load("res://hud.gd").new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	player.hp_changed.connect(hud.set_hp)
	player.charge_changed.connect(hud.set_charge)
	hud.set_hp(player.hp, player.max_hp)
	hud.set_act("ACT %d — %s" % [act + 1, GameState.ACT_NAMES[act]], GameState.ACT_PATHS[act])
	hud.set_memories(GameState.memories)
	hud.set_purged(0)


# ------------------------------------------------------------------ events ----

func _on_memory_touched(body: Node) -> void:
	if memory_taken or not body.is_in_group("player"):
		return
	memory_taken = true
	play_sfx("memory")
	var m: Dictionary = GameState.MEMORIES[act]
	hud.memory_flash(m["name"], m["line"], m["after"])
	GameState.complete_act(act)
	hud.set_memories(GameState.memories)
	# Let the flash breathe before the act hands over.
	get_tree().create_timer(3.6).timeout.connect(_finish_act)


func _finish_act() -> void:
	if act >= 2:
		GameState.go_to_ending()
	else:
		# Each act hands over to the memory it just recovered.
		GameState.go_to_cutscene("ring" if act == 0 else "drawing", act + 1)


func _on_boss_killed(_e) -> void:
	boss = null
	hud.hide_boss()
	hud.subtitle("Firewall shattered. Compile and export.", 4.0)
	_build_memory(player.global_position.x + 420.0)


func _on_enemy_killed(_e) -> void:
	purged += 1
	hud.set_purged(purged)


func _on_player_died() -> void:
	_set_state(State.DEAD)


func boss_hp_changed(hp: int, max_hp: int) -> void:
	if hud != null:
		hud.set_boss_hp(hp, max_hp)


# ------------------------------------------------------------------ state ----

func _set_state(s: int) -> void:
	state = s
	match s:
		State.PLAY:
			get_tree().paused = false
			GameState.running = true
			hud.hide_overlay()
		State.PAUSED:
			get_tree().paused = true
			GameState.running = false
			hud.show_overlay("PAUSED", "ESC to resume     M for the boot sector")
		State.DEAD:
			get_tree().paused = true
			GameState.running = false
			hud.show_overlay("PROCESS TERMINATED",
				"Any key to restart the act     M for the boot sector")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and state in [State.PLAY, State.PAUSED]:
		_set_state(State.PLAY if state == State.PAUSED else State.PAUSED)
		return

	var pressed: bool = (event is InputEventKey and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)
	if not pressed or state == State.PLAY:
		return
	if event is InputEventKey and event.keycode == KEY_M:
		GameState.go_to_map()
	elif state == State.DEAD:
		GameState.go_to_act(act)


# ---------------------------------------------------------------- process ----

func _process(delta: float) -> void:
	hud.set_timer(GameState.clock_text(), GameState.deletion_percent())
	_jitter_static(delta)

	if GameState.time_left <= 0.0 and state == State.PLAY:
		player.hp = 0
		_set_state(State.DEAD)
		hud.show_overlay("DELETED", "The cleanup finished first.     Any key to retry")
		return

	if state != State.PLAY or not is_instance_valid(player):
		return

	if player.global_position.y > KILL_Y:
		player.hp = 0
		_set_state(State.DEAD)
		return

	_drive_hotbar()

	var cam_x := player.global_position.x
	for l in _bg_layers:
		l["node"].position.x = cam_x * (1.0 - l["factor"])

	_apply_shake(delta)


# Mirrors the player's real cooldowns onto the Fortnite-style hotbar wipes.
func _drive_hotbar() -> void:
	# Slash and charge grey out entirely while the blade is away.
	hud.set_cooldown(0, 1.0 if not player.has_sword
		else clampf(player._attack_cd / player.attack_cooldown, 0.0, 1.0))
	hud.set_cooldown(1, 1.0 if not player.has_sword else 1.0 - player.charge_ratio)
	hud.set_cooldown(2, 0.0)
	hud.set_cooldown(3, 0.0 if player.air_jumps_left > 0 or player.is_on_floor() else 1.0)
	hud.set_cooldown(4, clampf(player.dash_cd / player.dash_cooldown, 0.0, 1.0))
	hud.set_cooldown(5, clampf(player.recall_cd / player.recall_cooldown, 0.0, 1.0))


func _jitter_static(delta: float) -> void:
	if _static_edges.is_empty():
		return
	# The dissolve creeps inward as the deletion runs down.
	_static_t += delta
	if _static_t < 0.09:
		return
	_static_t = 0.0
	var bite := 40.0 + GameState.deletion_percent() * 190.0
	var vp := get_viewport().get_visible_rect().size
	for e in _static_edges:
		var n: ColorRect = e["node"]
		match e["side"]:
			0: n.position = Vector2(randf() * bite, randf() * vp.y)
			1: n.position = Vector2(vp.x - randf() * bite, randf() * vp.y)
			2: n.position = Vector2(randf() * vp.x, randf() * bite)
			_: n.position = Vector2(randf() * vp.x, vp.y - randf() * bite)


func _apply_shake(delta: float) -> void:
	var cam: Camera2D = player.cam
	if cam == null:
		return
	if _shake_amount > 0.1:
		cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake_amount
		_shake_amount = move_toward(_shake_amount, 0.0, 70.0 * delta)
	else:
		cam.offset = Vector2.ZERO


func shake(amount: float) -> void:
	_shake_amount = max(_shake_amount, amount)


# ------------------------------------------------------------------ juice ----

func spawn_death_burst(pos: Vector2, color: Color) -> void:
	var p := CPUParticles2D.new()
	p.position = pos
	p.emitting = true
	p.one_shot = true
	p.amount = 18
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2(0, 700)
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 300.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	p.color = color
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(p)
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)


# The recall shockwave — the memories used as a weapon.
func spawn_memory_wave(pos: Vector2, radius: float) -> void:
	var ring := Util.make_sprite(null, Color(1.0, 0.85, 0.35, 0.55), Vector2(40, 40))
	ring.position = pos
	ring.z_index = 8
	add_child(ring)
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector2.ONE * (radius / 20.0), 0.35).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(ring, "modulate:a", 0.0, 0.4)
	tw.tween_callback(ring.queue_free)
	shake(9.0)


func spawn_shockwave(pos: Vector2, radius: float, color: Color) -> void:
	var ring := Util.make_sprite(null, color, Vector2(40, 40))
	ring.position = pos
	ring.z_index = 8
	add_child(ring)
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector2.ONE * (radius / 20.0), 0.28).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(ring, "modulate:a", 0.0, 0.32)
	tw.tween_callback(ring.queue_free)


func spawn_projectile(pos: Vector2, dir: Vector2, speed: float, dmg: int,
		color: Color = Color(0.95, 0.15, 0.18)) -> void:
	var p = load("res://projectile.gd").new()
	p.setup(dir, speed, dmg, color)
	p.position = pos
	add_child(p)


# The boss bar doubles as the firewall readout, so the player learns the rule
# from the HUD rather than from a tooltip.
func boss_shield_changed(up: bool) -> void:
	if hud == null:
		return
	if up:
		hud.show_boss("SYSTEM PURGE SENTINEL — FIREWALL UP   [E] RECALL")
		hud.subtitle("The firewall is back. Blades will not cut it.", 2.6)
	else:
		hud.show_boss("SYSTEM PURGE SENTINEL — FIREWALL DOWN")
		hud.subtitle("Firewall down. Hit it now.", 2.6)
		play_sfx("charge_full")


func maybe_drop_pickup(pos: Vector2) -> void:
	if _rng.randf() > 0.24:
		return
	var item = load("res://pickup.gd").new()
	item.texture = pickup_texture
	item.position = pos
	add_child(item)


# ------------------------------------------------------------------ audio ----

func _build_audio() -> void:
	for entry in [["swing", sfx_swing], ["jump", sfx_jump], ["hit", sfx_hit],
			["death", sfx_death], ["hurt", sfx_hurt], ["pickup", sfx_pickup]]:
		var p := AudioStreamPlayer.new()
		p.stream = entry[1]
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_sfx[entry[0]] = p

	if music != null:
		var m := AudioStreamPlayer.new()
		m.stream = music
		m.volume_db = -8.0
		m.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(m)
		m.play()


func play_sfx(sfx_name: String) -> void:
	var p = _sfx.get(sfx_name)
	if p != null and p.stream != null:
		p.play()
	else:
		Sfx.play(sfx_name)
