extends Area2D

const Util = preload("res://util.gd")

# A corrupted string of code, thrown by the Sentinel. Travels in a straight
# line, damages on contact, and dies on any wall or after its lifetime.

var velocity := Vector2.ZERO
var damage: int = 1
var life: float = 3.2
var tint := Color(0.95, 0.15, 0.18)


func setup(dir: Vector2, speed: float, dmg: int, color: Color = Color(0.95, 0.15, 0.18)) -> void:
	velocity = dir.normalized() * speed
	damage = dmg
	tint = color


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group("projectiles")

	var shape := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 18.0
	shape.shape = c
	add_child(shape)

	# Reads as a fragment of glitched text rather than a bullet.
	for i in range(5):
		var s := Util.make_sprite(null,
			Color(tint.r, tint.g, tint.b, randf_range(0.55, 1.0)),
			Vector2(randf_range(6.0, 20.0), randf_range(4.0, 8.0)))
		s.position = Vector2(randf_range(-14.0, 14.0), randf_range(-12.0, 12.0))
		add_child(s)

	body_entered.connect(_on_body)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	position += velocity * delta
	rotation += delta * 6.0


func _on_body(body: Node) -> void:
	if body.is_in_group("player"):
		body.take_damage(damage, (body.global_position - global_position).normalized())
		queue_free()
	elif body is StaticBody2D:
		queue_free()
