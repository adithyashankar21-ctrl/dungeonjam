extends Area2D

const Util = preload("res://util.gd")

# The thrown sword. Flies out, sticks where it lands, and flies back when
# recalled — cutting anything it passes through in both directions.
#
# It can hit the same enemy twice (once outbound, once on the return) but never
# twice in the same pass, which is what a per-target stamp is for.

const OUT_SPEED := 940.0
const BACK_SPEED := 1180.0
const MAX_DIST := 560.0

var thrower: Node2D
var damage: int = 2
var dir := Vector2.RIGHT
var state := "out"          # out | stuck | back
var _travelled: float = 0.0
var _hits: Dictionary = {}
var _t: float = 0.0
var _body: Node2D


func setup(who: Node2D, direction: Vector2, dmg: int) -> void:
	thrower = who
	dir = direction.normalized()
	damage = dmg


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group("thrown_sword")
	monitoring = true

	var shape := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 26.0
	shape.shape = c
	add_child(shape)

	# Same blade the hero carries, drawn standalone so it can spin freely.
	_body = Node2D.new()
	add_child(_body)
	_bar(Color(0.92, 0.94, 1.0), 5.0, 36.0, Vector2(0, -12.0))
	_bar(Color(0.72, 0.76, 0.85), 2.0, 29.0, Vector2(0, -12.0))
	_bar(Color(0.05, 0.05, 0.07), 18.0, 4.0, Vector2(0, 7.0))
	_bar(Color(0.05, 0.05, 0.07), 4.5, 11.0, Vector2(0, 13.0))


func _bar(color: Color, w: float, h: float, pos: Vector2) -> void:
	var s := Util.make_sprite(null, color, Vector2(w, h))
	s.position = pos
	_body.add_child(s)


func recall() -> void:
	if state != "back":
		state = "back"
		_hits.clear()


func _physics_process(delta: float) -> void:
	_t += delta
	_body.rotation += delta * (22.0 if state != "stuck" else 3.0)

	match state:
		"out":
			position += dir * OUT_SPEED * delta
			_travelled += OUT_SPEED * delta
			if _travelled >= MAX_DIST:
				state = "stuck"
		"stuck":
			position.y += sin(_t * 5.0) * 0.4
		"back":
			if not is_instance_valid(thrower):
				queue_free()
				return
			var to_owner: Vector2 = thrower.global_position - global_position
			if to_owner.length() < 46.0:
				thrower.catch_sword()
				queue_free()
				return
			position += to_owner.normalized() * BACK_SPEED * delta

	_cut()


func _cut() -> void:
	for b in get_overlapping_bodies():
		if not b.is_in_group("enemies"):
			continue
		var id := b.get_instance_id()
		if _hits.has(id):
			continue
		_hits[id] = true
		b.take_damage(damage, (b.global_position - global_position).normalized(), "blade")
