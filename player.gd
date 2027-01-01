extends CharacterBody2D

const Util = preload("res://util.gd")
const Figure = preload("res://figure.gd")

# Side-on platformer controller for THE LAST PIXEL.
#
# Movement is momentum-driven: you accelerate into a run and skid out of it.
#
# Jump feel is five things together:
#   variable height  — releasing early cuts the rise
#   coyote time      — you can still jump just after walking off a ledge
#   jump buffer      — pressing just before landing still jumps
#   DOUBLE JUMP      — one air jump, with a full flip so it reads instantly
#   squash & stretch — compress on impact, stretch on launch
#
# Attack is click-driven, not automatic:
#   tap  left click  — quick slash at the nearest thing in front of you
#   HOLD left click  — charges; release for a heavy sweep that hits everything
#                      around you, knocks harder, and shakes the screen

signal hp_changed(hp: int, max_hp: int)
signal charge_changed(t: float)
signal died

const SIZE := Vector2(24, 46)
const CHARGE_MIN := 0.28           # held at least this long counts as charged
const CHARGE_FULL := 0.85          # fully wound up

@export var run_speed: float = 430.0
@export var accel_ground: float = 2800.0
@export var accel_air: float = 1600.0
@export var friction_ground: float = 3200.0
@export var friction_air: float = 520.0
@export var gravity: float = 2150.0
@export var max_fall: float = 1500.0
@export var jump_velocity: float = -730.0
@export var air_jumps: int = 1
@export var air_jump_scale: float = 0.92
@export var jump_cut: float = 0.42
@export var coyote_time: float = 0.10
@export var jump_buffer: float = 0.12

@export var recall_cooldown: float = 5.0
@export var recall_radius: float = 300.0
@export var dash_speed: float = 900.0
@export var dash_time: float = 0.16
@export var dash_cooldown: float = 0.7

@export var max_hp: int = 5
@export var attack_range: float = 120.0
@export var attack_damage: int = 1
@export var charged_multiplier: int = 3
@export var attack_cooldown: float = 0.30
@export var invuln_ms: int = 900
@export var texture: Texture2D

var hp: int = 5
var invuln_until: int = 0
var cam: Camera2D
var facing: float = 1.0
var air_jumps_left: int = 0
var dash_cd: float = 0.0
var recall_cd: float = 0.0
var charge_ratio: float = 0.0
var has_sword: bool = true
var thrown_sword: Node = null

var _figure: Node2D
var _sprite: Sprite2D
var _visual: Node2D
var _coyote: float = 0.0
var _buffer: float = 0.0
var _was_on_floor: bool = false
var _attack_cd: float = 0.0
var _charging: bool = false
var _charge_t: float = 0.0
var _dash_t: float = 0.0


func _ready() -> void:
	add_to_group("player")
	# Main runs with PROCESS_MODE_ALWAYS so it can read input while paused.
	# Actors must opt back out, or they keep moving behind an overlay.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	hp = max_hp

	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 16.0

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	add_child(shape)

	if texture != null:
		_sprite = Util.make_sprite(texture, Color(0.95, 0.95, 1.0), Vector2(44, 56), true)
		_visual = _sprite
	else:
		_figure = Figure.new()
		_figure.setup("hero")
		_visual = _figure
	add_child(_visual)

	cam = Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
	cam.zoom = Vector2(1.25, 1.25)
	add_child(cam)

	hp_changed.emit(hp, max_hp)


func _physics_process(delta: float) -> void:
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	dash_cd = maxf(dash_cd - delta, 0.0)
	recall_cd = maxf(recall_cd - delta, 0.0)

	if _dash_t > 0.0:
		_dash_step(delta)
		return

	var on_floor := is_on_floor()
	if on_floor:
		air_jumps_left = air_jumps

	_move(delta, on_floor)
	_jump(delta, on_floor)
	_dash_start()

	move_and_slide()

	if is_on_floor() and not _was_on_floor:
		if _figure != null:
			_figure.land_squash()
		_sfx("land")
		var main := get_tree().get_first_node_in_group("main")
		if main != null:
			main.shake(2.5)
	_was_on_floor = is_on_floor()

	_attack(delta)
	_throw()
	_recall()
	_drive_visual()


# --------------------------------------------------------------- movement ----

func _move(delta: float, on_floor: bool) -> void:
	var dir := _input_axis()
	var accel := accel_ground if on_floor else accel_air
	var drag := friction_ground if on_floor else friction_air
	if absf(dir) > 0.05:
		velocity.x = move_toward(velocity.x, dir * run_speed, accel * delta)
		facing = signf(dir)
	else:
		velocity.x = move_toward(velocity.x, 0.0, drag * delta)

	if not on_floor:
		velocity.y = minf(velocity.y + gravity * delta, max_fall)


func _jump(delta: float, on_floor: bool) -> void:
	_coyote = coyote_time if on_floor else maxf(_coyote - delta, 0.0)
	_buffer = jump_buffer if Input.is_action_just_pressed("jump") else maxf(_buffer - delta, 0.0)

	if _buffer <= 0.0:
		pass
	elif _coyote > 0.0:
		velocity.y = jump_velocity
		_buffer = 0.0
		_coyote = 0.0
		if _figure != null:
			_figure.jump_stretch()
		_sfx("jump")
	elif air_jumps_left > 0:
		# Double jump. The flip is not decoration — it is how you read, at a
		# glance, that the second jump has been spent.
		air_jumps_left -= 1
		velocity.y = jump_velocity * air_jump_scale
		_buffer = 0.0
		if _figure != null:
			_figure.jump_stretch()
			_figure.air_flip(facing)
		_sfx("jump")

	# Releasing early cuts the rise short — variable jump height.
	if Input.is_action_just_released("jump") and velocity.y < 0.0:
		velocity.y *= jump_cut


func _dash_start() -> void:
	if not Input.is_action_just_pressed("dash") or dash_cd > 0.0:
		return
	_dash_t = dash_time
	dash_cd = dash_cooldown
	invuln_until = maxi(invuln_until, Time.get_ticks_msec() + int(dash_time * 1000.0))
	if _figure != null:
		_figure.dash_streak()
	_sfx("dash")


func _dash_step(delta: float) -> void:
	_dash_t -= delta
	velocity = Vector2(facing * dash_speed, 0.0)
	move_and_slide()
	if _figure != null:
		_figure.animate("dash", 1.0, velocity)


func _input_axis() -> float:
	var dir := Input.get_axis("move_left", "move_right")
	if absf(dir) < 0.05:
		var js := get_tree().get_first_node_in_group("joystick")
		if js != null:
			dir = js.value.x
	return clampf(dir, -1.0, 1.0)


# ----------------------------------------------------------------- attack ----

func _attack(delta: float) -> void:
	# Press fires a quick hit straight away so the click feels immediate, and
	# also opens the charge. Hold long enough and the release lands a heavy one.
	if Input.is_action_just_pressed("attack"):
		if not has_sword:
			_sfx("ui_deny")
			return
		_charging = true
		_charge_t = 0.0
		if _attack_cd <= 0.0:
			_swing(false)

	if _charging:
		var was := _charge_t
		_charge_t += delta
		if was < CHARGE_FULL and _charge_t >= CHARGE_FULL:
			_sfx("charge_full")
		charge_ratio = clampf(_charge_t / CHARGE_FULL, 0.0, 1.0)
		if _figure != null:
			_figure.set_charge(charge_ratio if _charge_t >= CHARGE_MIN else 0.0)
		charge_changed.emit(charge_ratio if _charge_t >= CHARGE_MIN else 0.0)

	if Input.is_action_just_released("attack"):
		if _charge_t >= CHARGE_MIN:
			_swing(true)
		_charging = false
		_charge_t = 0.0
		charge_ratio = 0.0
		if _figure != null:
			_figure.set_charge(0.0)
		charge_changed.emit(0.0)


# Right click throws the blade; right click again calls it home. It cuts on
# the way out and on the way back.
func _throw() -> void:
	if not Input.is_action_just_pressed("throw"):
		return

	if has_sword:
		has_sword = false
		if _figure != null:
			_figure.set_sword_visible(false)
		var s = load("res://sword.gd").new()
		s.setup(self, Vector2(facing, 0.0), attack_damage * 2)
		s.global_position = global_position + Vector2(facing * 26.0, -6.0)
		get_parent().add_child(s)
		thrown_sword = s
		_sfx("swing")
	elif is_instance_valid(thrown_sword):
		thrown_sword.recall()
		_sfx("dash")


func catch_sword() -> void:
	has_sword = true
	thrown_sword = null
	if _figure != null:
		_figure.set_sword_visible(true)
	_sfx("charge_full")


func _swing(charged: bool) -> void:
	_attack_cd = attack_cooldown * (1.7 if charged else 1.0)
	var reach := attack_range * (1.75 if charged else 1.0)
	var dmg := attack_damage * (charged_multiplier if charged else 1)

	if _figure != null:
		_figure.swing(charged)
	_sfx("charged" if charged else "swing")

	var main := get_tree().get_first_node_in_group("main")
	if charged and main != null:
		main.shake(13.0)

	if charged:
		# A full sweep: everything in reach, whichever side it is on.
		for e in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(e):
				continue
			var to_e: Vector2 = e.global_position - global_position
			if to_e.length() <= reach:
				e.take_damage(dmg, to_e.normalized(), "blade")
		return

	var target := _nearest_in_front(reach)
	if target != null:
		var d: Vector2 = target.global_position - global_position
		target.take_damage(dmg, d.normalized(), "blade")


# RECALL — the memories used as a weapon. This is the only thing that hurts
# the Sentinel's firewall, and it scales with how much of himself he has got
# back, which is the whole point of the story.
func _recall() -> void:
	if not Input.is_action_just_pressed("recall"):
		return
	if recall_cd > 0.0 or GameState.memories <= 0:
		return
	recall_cd = recall_cooldown
	var radius := recall_radius + GameState.memories * 45.0
	var power := 2 + GameState.memories * 3

	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.spawn_memory_wave(global_position, radius)
		main.play_sfx("recall")

	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var to_e: Vector2 = e.global_position - global_position
		if to_e.length() <= radius:
			e.take_damage(power, to_e.normalized(), "memory")


func _nearest_in_front(reach: float) -> Node2D:
	var best: Node2D = null
	var best_d := reach
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var to_e: Vector2 = e.global_position - global_position
		# In front, or close enough that a strict facing test would feel unfair.
		if absf(to_e.x) > 16.0 and signf(to_e.x) != facing:
			continue
		var d := to_e.length()
		if d <= best_d:
			best_d = d
			best = e
	return best


# ----------------------------------------------------------------- visual ----

func _drive_visual() -> void:
	if _figure != null:
		_figure.face(facing)
		var ratio: float = absf(velocity.x) / run_speed
		if not is_on_floor():
			_figure.animate("jump" if velocity.y < 0.0 else "fall", ratio, velocity)
		elif absf(velocity.x) > 12.0:
			_figure.animate("run", ratio, velocity)
		else:
			_figure.animate("idle", 0.0, velocity)
	elif _sprite != null:
		_sprite.flip_h = facing < 0.0

	if _is_invulnerable():
		_visual.modulate.a = 0.4 if (Time.get_ticks_msec() / 90) % 2 == 0 else 1.0
	else:
		_visual.modulate.a = 1.0


func _is_invulnerable() -> bool:
	return Time.get_ticks_msec() < invuln_until


# ------------------------------------------------------------------ damage ----

func take_damage(amount: int, from_dir: Vector2 = Vector2.ZERO) -> void:
	if _is_invulnerable() or hp <= 0:
		return
	hp -= amount
	invuln_until = Time.get_ticks_msec() + invuln_ms
	velocity = Vector2(signf(from_dir.x) * 300.0, -330.0)

	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.play_sfx("hurt")
		main.shake(10.0)

	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		died.emit()


func heal(amount: int) -> void:
	hp = min(hp + amount, max_hp)
	hp_changed.emit(hp, max_hp)


func _sfx(sfx_name: String) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.play_sfx(sfx_name)
