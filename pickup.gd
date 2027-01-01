extends Area2D

const Util = preload("res://util.gd")

# Health pickup. Dropped on enemy death — this is what makes walking back
# into a cleared room worth doing.

@export var texture: Texture2D

var heal_amount: int = 1
var _bob_from: float = 0.0


func _ready() -> void:
	add_to_group("pickups")
	process_mode = Node.PROCESS_MODE_PAUSABLE

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 26.0
	shape.shape = circle
	add_child(shape)

	var sprite := Util.make_sprite(texture, Color(0.95, 0.30, 0.42), Vector2(28, 28), true)
	add_child(sprite)

	_bob_from = global_position.y
	var tw := create_tween().set_loops()
	tw.tween_property(self, "global_position:y", _bob_from - 8.0, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "global_position:y", _bob_from, 0.6).set_trans(Tween.TRANS_SINE)

	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player"):
		return
	body.heal(heal_amount)
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.play_sfx("pickup")
	queue_free()
