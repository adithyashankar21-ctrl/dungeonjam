extends CharacterBody2D

const Util = preload("res://util.gd")
const Figure = preload("res://figure.gd")

# Three hostiles, one script.
#
#   bug      Glitch Bug — a floating pixel corruption. Ignores gravity, drifts
#            toward you in a straight line. Act 1 fodder.
#   shadow   Humanoid Shadow — a data fragment that walks the ground and tries
#            to siphon memories. Patrols, then charges.
#   sentinel System Purge Sentinel — the Act 3 boss. Heavy, slow, and only
#            vulnerable while its firewall is down.

signal killed(enemy)

const GRAVITY := 2150.0
const MAX_FALL := 1500.0

@export var texture: Texture2D

var kind := "bug"
var hp: int = 1
var max_hp: int = 1
var speed: float = 150.0
var contact_damage: int = 1
var contact_range: float = 44.0
var body_size := Vector2(26, 46)
var color := Color(0.92, 0.16, 0.20)
var flies: bool = false
var is_boss: bool = false
var active: bool = true
var aggro_range: float = 420.0
var patrol_half: float = 170.0
var atk_kind := "none"          # none | dive | shoot | lunge
var atk_cd_max: float = 2.4
var atk_range: float = 420.0
var keep_dist: float = 0.0      # shooters hold this gap
var room_index: int = 0

var shield_up: bool = false
var shield_timer: float = 0.0
var boss_state := "chase"
var _atk_cd: float = 2.0
var _windup: float = 0.0
var _atk_toggle: bool = false
var _burst: float = 0.0
var _burst_dir := Vector2.ZERO
var _burst_speed: float = 0.0
var _home := Vector2.ZERO
var _dir: float = -1.0
var _knock: float = 0.0
var _t: float = 0.0
var _visual: Node2D
var _figure: Node2D
var _sprite: Sprite2D


func setup(k: String, _room: int = 0, tex: Texture2D = null, depth: int = 0) -> void:
	kind = k
	texture = tex
	match k:
		"bug":
			hp = 1
			speed = 130.0
			body_size = Vector2(40, 34)
			color = Color(0.92, 0.16, 0.20)
			contact_range = 40.0
			flies = true
			atk_kind = "dive"
			atk_cd_max = 2.2
			atk_range = 330.0
		"wisp":
			hp = 2
			speed = 105.0
			body_size = Vector2(36, 34)
			color = Color(0.62, 0.35, 0.98)
			contact_range = 34.0
			flies = true
			atk_kind = "shoot"
			atk_cd_max = 1.9
			atk_range = 520.0
			keep_dist = 300.0
		"shadow":
			hp = 3
			speed = 175.0
			body_size = Vector2(30, 54)
			color = Color(0.68, 0.70, 0.76)
			contact_range = 48.0
			atk_kind = "lunge"
			atk_cd_max = 2.6
			atk_range = 260.0
		"sentinel":
			hp = 24
			speed = 205.0
			body_size = Vector2(70, 132)
			color = Color(0.86, 0.10, 0.14)
			contact_range = 92.0
			aggro_range = 4000.0
			is_boss = true
			shield_up = true
	hp += int(depth / 2)
	max_hp = hp


func _ready() -> void:
	add_to_group("enemies")
	if is_boss:
		add_to_group("boss")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 16.0
	_home = global_position

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(body_size.x * 0.8, body_size.y)
	shape.shape = rect
	add_child(shape)

	if texture != null:
		_sprite = Util.make_sprite(texture, color, body_size, true)
		_visual = _sprite
	else:
		_figure = Figure.new()
		_figure.setup(kind)
		_visual = _figure
	add_child(_visual)


func _physics_process(delta: float) -> void:
	_t += delta

	# Fell out of the level.
	if global_position.y > 2000.0:
		queue_free()
		return

	_knock = move_toward(_knock, 0.0, 1400.0 * delta)
	var player := get_tree().get_first_node_in_group("player")

	if player == null or not active:
		if not flies:
			velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
		velocity.x = _knock
		move_and_slide()
		return

	var to_player: Vector2 = player.global_position - global_position

	if is_boss:
		_boss_brain(delta, to_player)
	else:
		_npc_brain(delta, to_player)

	_pose()

	if to_player.length() < contact_range:
		player.take_damage(contact_damage, to_player.normalized())


func _fly(to_player: Vector2, _delta: float) -> void:
	# Drifts at you with a lazy sine wobble, which is what makes a Glitch Bug
	# read as corruption rather than a chasing animal.
	var dir := to_player.normalized()
	var want := speed
	if keep_dist > 0.0:
		# Back off if too close, drift in if too far — hover at range.
		var gap := to_player.length()
		if gap < keep_dist * 0.8:
			dir = -dir
		elif gap < keep_dist:
			want = 0.0
	velocity = dir * want + Vector2(_knock, sin(_t * 4.0) * 40.0)
	_dir = signf(to_player.x)
	move_and_slide()


func _walk(to_player: Vector2, delta: float) -> void:
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)

	var chasing := absf(to_player.x) < aggro_range and absf(to_player.y) < 200.0
	if chasing:
		_dir = signf(to_player.x)
	elif is_on_wall() or absf(global_position.x - _home.x) > patrol_half:
		_dir = -_dir if is_on_wall() else -signf(global_position.x - _home.x)

	velocity.x = _dir * (speed if chasing else speed * 0.4) + _knock
	move_and_slide()


# Every non-boss hostile shares one brain: move, then look for an opening.
# Attacks are always telegraphed by a wind-up flash, so they can be dodged.
func _npc_brain(delta: float, to_player: Vector2) -> void:
	var dist := to_player.length()

	# Mid-attack: dive and lunge commit to a direction for a fixed burst.
	if _burst > 0.0:
		_burst -= delta
		if not flies:
			velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
		velocity.x = _burst_dir.x * _burst_speed
		if flies:
			velocity.y = _burst_dir.y * _burst_speed
		move_and_slide()
		return

	if boss_state == "windup":
		_windup -= delta
		if flies:
			velocity = Vector2(0, sin(_t * 12.0) * 30.0)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 1600.0 * delta)
			velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
		move_and_slide()
		if _windup <= 0.0:
			_npc_attack(to_player)
			boss_state = "chase"
			_atk_cd = atk_cd_max
		return

	if flies:
		_fly(to_player, delta)
	else:
		_walk(to_player, delta)

	_atk_cd -= delta
	if _atk_cd <= 0.0 and atk_kind != "none" and dist < atk_range:
		boss_state = "windup"
		_windup = 0.42 if atk_kind == "shoot" else 0.34
		_dir = signf(to_player.x) if absf(to_player.x) > 4.0 else _dir
		_flash(Color(2.6, 2.2, 2.2))


func _npc_attack(to_player: Vector2) -> void:
	var main := get_tree().get_first_node_in_group("main")
	match atk_kind:
		"dive":
			# Commits to where you were, so sidestepping beats it.
			_burst_dir = to_player.normalized()
			_burst_speed = 640.0
			_burst = 0.42
			if main != null:
				main.play_sfx("dash")
		"lunge":
			_burst_dir = Vector2(signf(to_player.x), 0.0)
			_burst_speed = 700.0
			_burst = 0.30
			velocity.y = -220.0
			if main != null:
				main.play_sfx("swing")
		"shoot":
			if main != null:
				main.spawn_projectile(global_position, to_player.normalized(), 400.0, 1,
					Color(0.72, 0.45, 1.0))
				main.play_sfx("glitch")


# The Sentinel: walks you down, and every couple of seconds telegraphs an
# attack — a ground slam up close, a volley of corrupted code at range.
func _boss_brain(delta: float, to_player: Vector2) -> void:
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)

	# The firewall regenerates a while after Recall strips it.
	if not shield_up:
		shield_timer -= delta
		if shield_timer <= 0.0:
			shield_up = true
			_notify_shield()

	_dir = signf(to_player.x) if absf(to_player.x) > 4.0 else _dir

	if boss_state == "windup":
		_windup -= delta
		velocity.x = _knock
		move_and_slide()
		if _windup <= 0.0:
			_boss_attack(to_player)
			boss_state = "chase"
			_atk_cd = 2.4
		return

	_atk_cd -= delta
	velocity.x = _dir * speed + _knock
	move_and_slide()

	if _atk_cd <= 0.0 and absf(to_player.x) < 1000.0:
		boss_state = "windup"
		_windup = 0.55
		_flash(Color(2.4, 1.6, 1.6))
		var main := get_tree().get_first_node_in_group("main")
		if main != null:
			main.play_sfx("glitch")


func _boss_attack(to_player: Vector2) -> void:
	var main := get_tree().get_first_node_in_group("main")
	# It closes fast enough that a pure distance check would only ever slam, so
	# alternate: slam, then volley, then slam.
	_atk_toggle = not _atk_toggle
	if to_player.length() < 260.0 and _atk_toggle:
		# Ground slam: a shockwave centred on the Sentinel.
		var player := get_tree().get_first_node_in_group("player")
		if player != null and player.global_position.distance_to(global_position) < 300.0:
			player.take_damage(1, (player.global_position - global_position).normalized())
		if main != null:
			main.spawn_shockwave(global_position, 300.0, Color(0.95, 0.20, 0.22, 0.5))
			main.shake(14.0)
			main.play_sfx("boss_hit")
		# Back off after a slam so the next attack has room to be a volley.
		_knock = -signf(to_player.x) * 340.0
	else:
		# Volley: three corrupted strings fanned at the player.
		if main == null:
			return
		for i in range(3):
			var spread := deg_to_rad(-12.0 + i * 12.0)
			var dir := to_player.normalized().rotated(spread)
			main.spawn_projectile(global_position + Vector2(0, -40.0), dir, 420.0, 1)
		main.play_sfx("swing")


func _notify_shield() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.boss_shield_changed(shield_up)


func _flash(c: Color) -> void:
	_visual.modulate = c
	var tw := create_tween()
	tw.tween_property(_visual, "modulate", Color.WHITE, 0.18)


func _pose() -> void:
	if _figure != null:
		_figure.face(_dir)
		if flies:
			_figure.animate("idle", 0.0, velocity)
		elif not is_on_floor():
			_figure.animate("jump" if velocity.y < 0.0 else "fall", 0.5, velocity)
		elif absf(velocity.x) > 10.0:
			_figure.animate("run", clampf(absf(velocity.x) / speed, 0.0, 1.0), velocity)
		else:
			_figure.animate("idle", 0.0, velocity)
	elif _sprite != null:
		_sprite.flip_h = _dir < 0.0


func take_damage(amount: int, from_dir: Vector2 = Vector2.ZERO, source: String = "blade") -> void:
	# A sword will not cut a firewall. Only the recovered memories bring it down,
	# and only while it is down does anything else land.
	if is_boss and shield_up:
		if source != "memory":
			_flash(Color(0.5, 0.8, 2.4))
			var m := get_tree().get_first_node_in_group("main")
			if m != null:
				m.play_sfx("ui_deny")
			return
		shield_up = false
		shield_timer = 7.0
		_notify_shield()

	hp -= amount
	_knock = signf(from_dir.x) * (120.0 if is_boss else 300.0)
	if not flies and not is_boss:
		velocity.y = -180.0
	active = true

	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.play_sfx("boss_hit" if is_boss else "hit")
		if is_boss:
			main.boss_hp_changed(hp, max_hp)

	_visual.modulate = Color(3, 3, 3)
	var tw := create_tween()
	tw.tween_property(_visual, "modulate", Color.WHITE, 0.12)

	if hp <= 0:
		_die()


func _die() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.play_sfx("death")
		main.spawn_death_burst(global_position, color)
		if not is_boss:
			main.maybe_drop_pickup(global_position)
	killed.emit(self)
	remove_from_group("enemies")
	queue_free()
