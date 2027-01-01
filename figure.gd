extends Node2D

const Util = preload("res://util.gd")

# Characters for THE LAST PIXEL, generated entirely in code.
#
# The hero is an ink stick figure carrying a white glow outline — every part is
# drawn twice, a larger glow copy behind a solid core, which is what makes him
# read against the black wireframe void of Act 1.
#
# Rig, root outward:
#   figure        scale.x = facing, rotation = the double-jump flip
#     _rig        pivots at the FEET so squash-and-stretch lands correctly
#       legs      thigh pivot -> shin pivot, so knees bend
#       _upper    leans with speed; carries arms, torso, head, sword
#
# Kinds: hero, bug (Glitch Bug), shadow (Humanoid Shadow), sentinel (boss).
# States: idle, run, jump, fall, dash. Attacks overlay via swing().

const INK := Color(0.05, 0.05, 0.06)

const KINDS := {
	"hero": {
		"h": 60.0, "hip": 24.0, "torso": 16.0, "head": 10.0,
		"thigh": 12.0, "shin": 12.0, "arm": 11.0, "limb_w": 4.4,
		"body": INK, "glow": Color(1, 1, 1, 0.95), "sword": true, "humanoid": true,
	},
	"shadow": {
		"h": 54.0, "hip": 21.0, "torso": 14.0, "head": 9.0,
		"thigh": 11.0, "shin": 11.0, "arm": 9.5, "limb_w": 5.6,
		"body": Color(0.62, 0.64, 0.70, 0.80), "glow": Color(0.85, 0.88, 0.95, 0.28),
		"sword": false, "humanoid": true,
	},
	"sentinel": {
		"h": 132.0, "hip": 52.0, "torso": 34.0, "head": 22.0,
		"thigh": 26.0, "shin": 26.0, "arm": 24.0, "limb_w": 12.0,
		"body": Color(0.86, 0.10, 0.14), "glow": Color(1.0, 0.30, 0.30, 0.35),
		"sword": false, "humanoid": true,
	},
	"bug": {
		"h": 34.0, "body": Color(0.92, 0.16, 0.20), "glow": Color(1.0, 0.35, 0.35, 0.30),
		"humanoid": false, "sword": false,
	},
	"wisp": {
		"h": 32.0, "body": Color(0.62, 0.35, 0.98), "glow": Color(0.75, 0.55, 1.0, 0.35),
		"humanoid": false, "sword": false,
	},
}

var kind := "hero"
var height := 60.0

var _rig: Node2D
var _upper: Node2D
var _head: Node2D
var _sword: Node2D
var _slash: Node2D
var _charge_orb: Sprite2D
var _bug: Node2D

var _legs: Array = []
var _arms: Array = []
var _eyes: Array = []

var _glow := Color(0, 0, 0, 0)
var _state := "idle"
var _ratio := 0.0
var _vel := Vector2.ZERO
var _phase := 0.0
var _t := 0.0
var _lean := 0.0
var _squash := Vector2.ONE
var _attacking := false
var _hip_y := 0.0
var _blink_at := 2.0
var _blink_until := -1.0


func setup(k: String) -> void:
	kind = k if KINDS.has(k) else "hero"


func _ready() -> void:
	var c: Dictionary = KINDS[kind]
	height = c["h"]
	_glow = c["glow"]

	_rig = Node2D.new()
	_rig.position = Vector2(0, height * 0.5)
	add_child(_rig)

	if not c["humanoid"]:
		_build_bug(c)
		return

	_hip_y = -float(c["hip"])
	_build_legs(c)

	_upper = Node2D.new()
	_upper.position = Vector2(0, _hip_y)
	_rig.add_child(_upper)

	_build_arms(c)
	_bar(c["body"], float(c["limb_w"]) * 1.05, float(c["torso"]),
		Vector2(0, -float(c["torso"]) * 0.5), _upper, 1)
	_build_head(c)

	if c["sword"]:
		_build_sword(c)
		_build_slash(c)
		_build_charge_orb()


# A Glitch Bug: a little pixel-art blob of red squares with two eyes.
func _build_bug(c: Dictionary) -> void:
	_bug = Node2D.new()
	_rig.add_child(_bug)
	var px := 6.0
	# Bug: a squat corruption. Wisp: a floating diamond with one eye.
	var pattern := [
		"  ####  ",
		" ###### ",
		"########",
		"##.##.##",
		"########",
		"## ## ##",
		"#      #",
	] if kind == "bug" else [
		"   ##   ",
		"  ####  ",
		" ###### ",
		"##.##.##",
		" ###### ",
		"  ####  ",
		"   ##   ",
	]
	for r in pattern.size():
		var row: String = pattern[r]
		for col in row.length():
			var ch := row[col]
			if ch == " ":
				continue
			var color: Color = Color(0.06, 0.06, 0.08) if ch == "." else c["body"]
			var s := _bar(color, px, px,
				Vector2((col - row.length() * 0.5) * px, -(pattern.size() - r) * px), _bug, 0)
			if ch == ".":
				_eyes.append(s)


func _build_legs(c: Dictionary) -> void:
	var w: float = c["limb_w"]
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_legs.append(_limb(c["body"], w, float(c["thigh"]), float(c["shin"]),
			Vector2(w * 0.6 * side, _hip_y), _rig, -3 if i == 0 else -1))


func _build_arms(c: Dictionary) -> void:
	var w: float = c["limb_w"] * 0.9
	var shoulder := -float(c["torso"]) + 3.0
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_arms.append(_limb(c["body"], w, float(c["arm"]), float(c["arm"]),
			Vector2(w * 0.5 * side, shoulder), _upper, -2 if i == 0 else 4))


func _build_head(c: Dictionary) -> void:
	var r: float = c["head"]
	_head = Node2D.new()
	_head.position = Vector2(0, -float(c["torso"]) - r * 0.9)
	_head.z_index = 5
	_upper.add_child(_head)
	_circle(c["body"], r, Vector2.ZERO, _head, 0)

	if kind == "sentinel":
		# The Sentinel is faceless except for two burning scanner slits.
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var slit := _bar(Color(1.0, 0.25, 0.25), r * 0.42, r * 0.16,
				Vector2(r * 0.38 * side, -r * 0.05), _head, 3)
			_eyes.append(slit)
	elif kind == "shadow":
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			_eyes.append(_circle(Color(0.95, 0.97, 1.0, 0.9), r * 0.16,
				Vector2(r * 0.34 * side, -r * 0.06), _head, 3))


func _build_sword(c: Dictionary) -> void:
	var hand: Node2D = _arms[1]["lo"]
	_sword = Node2D.new()
	_sword.position = Vector2(0, float(c["arm"]) * 0.92)
	_sword.rotation = -0.4
	hand.add_child(_sword)

	var blade := 36.0
	_bar(Color(0.92, 0.94, 1.0), 5.0, blade, Vector2(0, -blade * 0.5 + 6.0), _sword, 1)
	_bar(Color(0.72, 0.76, 0.85), 2.0, blade * 0.8, Vector2(0, -blade * 0.5 + 6.0), _sword, 2)
	_bar(INK, 18.0, 4.0, Vector2(0, 5.0), _sword, 2)
	_bar(INK, 4.5, 11.0, Vector2(0, 11.0), _sword, 1)


func _build_slash(c: Dictionary) -> void:
	_slash = Node2D.new()
	_slash.visible = false
	_slash.z_index = 6
	_upper.add_child(_slash)
	var reach := float(c["arm"]) * 2.8
	for i in 7:
		var a := -1.05 + i * 0.35
		var chip := _bar(Color(1, 1, 1, 0.95), 3.6, 13.0 - absf(i - 3.0) * 2.0,
			Vector2(cos(a) * reach, sin(a) * reach), _slash, 0)
		chip.rotation = a


func _build_charge_orb() -> void:
	_charge_orb = _circle(Color(1, 1, 1, 0.9), 7.0, Vector2(0, -6.0), _upper, 7)
	_charge_orb.visible = false


# ------------------------------------------------------------- part builders ----

# Every part is optionally drawn twice: a larger glow copy behind a solid core.
func _bar(color: Color, w: float, h: float, pos: Vector2, parent: Node, z: int) -> Sprite2D:
	if _glow.a > 0.0:
		var g := Sprite2D.new()
		g.texture = Util.solid_texture(_glow)
		g.scale = Vector2(w + 3.0, h + 3.0) / 8.0
		g.position = pos
		g.z_index = z - 1
		parent.add_child(g)

	var s := Sprite2D.new()
	s.texture = Util.solid_texture(color)
	s.scale = Vector2(w, h) / 8.0
	s.position = pos
	s.z_index = z
	parent.add_child(s)
	return s


func _circle(color: Color, radius: float, pos: Vector2, parent: Node, z: int) -> Sprite2D:
	const SRC := 24
	if _glow.a > 0.0:
		var g := Sprite2D.new()
		g.texture = Util.circle_texture(_glow, SRC)
		g.scale = Vector2.ONE * ((radius + 2.0) / float(SRC))
		g.position = pos
		g.z_index = z - 1
		parent.add_child(g)

	var s := Sprite2D.new()
	s.texture = Util.circle_texture(color, SRC)
	s.scale = Vector2.ONE * (radius / float(SRC))
	s.position = pos
	s.z_index = z
	parent.add_child(s)
	return s


# A two-bone limb. Each joint is an unscaled pivot so children keep their scale.
func _limb(color: Color, w: float, upper_len: float, lower_len: float,
		pos: Vector2, parent: Node, z: int) -> Dictionary:
	var up := Node2D.new()
	up.position = pos
	up.z_index = z
	parent.add_child(up)
	var b := _bar(color, w, upper_len, Vector2(0, upper_len * 0.5), up, 0)
	b.offset = Vector2.ZERO

	var lo := Node2D.new()
	lo.position = Vector2(0, upper_len)
	up.add_child(lo)
	_bar(color, w * 0.9, lower_len, Vector2(0, lower_len * 0.5), lo, 0)
	_bar(color, w * 1.9, w * 0.9, Vector2(w * 0.4, lower_len), lo, 0)

	return { "up": up, "lo": lo }


# ------------------------------------------------------------------- API ----

func animate(state: String, ratio: float, vel: Vector2 = Vector2.ZERO) -> void:
	_state = state
	_ratio = clampf(ratio, 0.0, 1.0)
	_vel = vel


func face(dir_x: float) -> void:
	if dir_x > 0.1:
		scale.x = absf(scale.x)
	elif dir_x < -0.1:
		scale.x = -absf(scale.x)


func set_moving(v: bool) -> void:
	animate("run" if v else "idle", 1.0 if v else 0.0)


func jump_stretch() -> void:
	_squash = Vector2(0.80, 1.24)


func land_squash() -> void:
	_squash = Vector2(1.30, 0.72)


# The double-jump flip. Rotating the root works because facing lives on scale.x
# and every pose writes to children, so nothing fights this.
func air_flip(dir: float) -> void:
	var tw := create_tween()
	rotation = 0.0
	tw.tween_property(self, "rotation", TAU * signf(dir if dir != 0.0 else 1.0), 0.42) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): rotation = 0.0)


func dash_streak() -> void:
	_squash = Vector2(1.35, 0.78)
	modulate = Color(1.6, 1.6, 1.9)
	var tw := create_tween()
	tw.tween_property(self, "modulate", Color.WHITE, 0.22)


# 0 = not charging, 1 = fully wound. Drives the orb over the sword hand.
func set_charge(t: float) -> void:
	if _charge_orb == null:
		return
	if t <= 0.001:
		_charge_orb.visible = false
		return
	_charge_orb.visible = true
	_charge_orb.scale = Vector2.ONE * ((5.0 + t * 13.0) / 24.0)
	_charge_orb.modulate = Color(1, 1, 1).lerp(Color(1.0, 0.45, 0.15), t)
	_charge_orb.modulate.a = 0.55 + 0.45 * sin(_t * 22.0) * t


# Hidden while the blade is in flight.
func set_sword_visible(v: bool) -> void:
	if _sword != null:
		_sword.visible = v


func swing(charged: bool = false) -> void:
	if _arms.is_empty() or _attacking:
		return
	_attacking = true
	var up: Node2D = _arms[1]["up"]
	var lo: Node2D = _arms[1]["lo"]
	var wind := 0.09 if charged else 0.06
	var cut := 0.13 if charged else 0.08

	var tw := create_tween()
	tw.tween_property(up, "rotation", -2.5, wind).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(lo, "rotation", -0.85, wind)
	tw.tween_property(up, "rotation", 1.55, cut).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(lo, "rotation", 0.3, cut)
	tw.tween_property(up, "rotation", 0.0, 0.15).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(lo, "rotation", 0.0, 0.15)
	tw.tween_callback(func(): _attacking = false)

	if _slash == null:
		return
	_slash.visible = true
	_slash.rotation = -1.25
	_slash.scale = Vector2.ONE * (1.7 if charged else 1.0)
	_slash.modulate = Color(1.0, 0.55, 0.2, 1.0) if charged else Color(1, 1, 1, 1)
	var st := create_tween()
	st.tween_property(_slash, "rotation", 1.35, 0.18 if charged else 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	st.parallel().tween_property(_slash, "modulate:a", 0.0, 0.2)
	st.tween_callback(func(): _slash.visible = false)


# ------------------------------------------------------------- animation ----

func _process(delta: float) -> void:
	_t += delta

	if _bug != null:
		_bug.position.y = sin(_t * 3.4) * 5.0
		_bug.rotation = sin(_t * 2.1) * 0.10
		return

	match _state:
		"run":
			_run_pose(delta)
		"jump":
			_air_pose(true)
		"fall":
			_air_pose(false)
		"dash":
			_dash_pose()
		_:
			_idle_pose()

	_squash = _squash.lerp(Vector2.ONE, clampf(delta * 11.0, 0.0, 1.0))
	if _rig != null:
		_rig.scale = _squash
	if _upper != null:
		_upper.rotation = lerp(_upper.rotation, _lean, clampf(delta * 12.0, 0.0, 1.0))
	_blink()


func _run_pose(delta: float) -> void:
	_phase += delta * (7.0 + 16.0 * _ratio)
	var sw := sin(_phase)
	var co := cos(_phase)
	_lean = 0.18 + 0.22 * _ratio

	_legs[0]["up"].rotation = sw * 0.95
	_legs[1]["up"].rotation = -sw * 0.95
	_legs[0]["lo"].rotation = maxf(-co, 0.0) * 1.25
	_legs[1]["lo"].rotation = maxf(co, 0.0) * 1.25

	if not _attacking:
		_arms[0]["up"].rotation = -sw * 0.85
		_arms[0]["lo"].rotation = -0.40 - maxf(sw, 0.0) * 0.55
		_arms[1]["up"].rotation = sw * 0.85
		_arms[1]["lo"].rotation = -0.40 - maxf(-sw, 0.0) * 0.55

	_upper.position.y = _hip_y - absf(sin(_phase)) * 2.6


func _air_pose(rising: bool) -> void:
	_lean = 0.12 if rising else -0.08
	if rising:
		_legs[1]["up"].rotation = -0.85
		_legs[1]["lo"].rotation = 1.40
		_legs[0]["up"].rotation = 0.50
		_legs[0]["lo"].rotation = 0.80
		if not _attacking:
			_arms[0]["up"].rotation = -1.25
			_arms[1]["up"].rotation = -0.95
	else:
		_legs[1]["up"].rotation = 0.48
		_legs[1]["lo"].rotation = 0.40
		_legs[0]["up"].rotation = -0.48
		_legs[0]["lo"].rotation = 0.85
		if not _attacking:
			_arms[0]["up"].rotation = 0.85
			_arms[1]["up"].rotation = 1.05
	_upper.position.y = _hip_y


func _dash_pose() -> void:
	_lean = 0.62
	_legs[0]["up"].rotation = 0.95
	_legs[1]["up"].rotation = -0.75
	_legs[0]["lo"].rotation = 0.35
	_legs[1]["lo"].rotation = 0.95
	if not _attacking:
		_arms[0]["up"].rotation = 1.5
		_arms[1]["up"].rotation = 1.2
	_upper.position.y = _hip_y


func _idle_pose() -> void:
	_phase = 0.0
	_lean = 0.0
	var k := 0.16
	for l in _legs:
		l["up"].rotation = lerp(l["up"].rotation, 0.0, k)
		l["lo"].rotation = lerp(l["lo"].rotation, 0.0, k)
	if not _attacking:
		for a in _arms:
			a["up"].rotation = lerp(a["up"].rotation, 0.0, k)
			a["lo"].rotation = lerp(a["lo"].rotation, -0.14, k)
	_upper.position.y = _hip_y + sin(_t * 2.6) * 0.9


func _blink() -> void:
	if _eyes.is_empty() or kind == "sentinel":
		return
	if _blink_until > 0.0:
		if _t > _blink_until:
			_blink_until = -1.0
			_blink_at = _t + randf_range(2.0, 5.0)
			for e in _eyes:
				e.scale.y = e.scale.x
	elif _t > _blink_at:
		_blink_until = _t + 0.09
		for e in _eyes:
			e.scale.y = e.scale.x * 0.15
