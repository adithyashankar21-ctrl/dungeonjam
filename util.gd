extends RefCounted

# Small helpers so the game is playable with zero art: anything that has no
# texture assigned falls back to a solid-colour sprite of the right size.

static func solid_texture(color: Color) -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)


# Builds a centred Sprite2D sized to `size`.
# uniform = true keeps the source aspect ratio (use for characters),
# uniform = false stretches to fill (use for walls and floors).
static func make_sprite(tex: Texture2D, fallback_color: Color, size: Vector2, uniform: bool = false) -> Sprite2D:
	var s := Sprite2D.new()
	if tex != null:
		s.texture = tex
	else:
		s.texture = solid_texture(fallback_color)
		uniform = false
	var tsize: Vector2 = s.texture.get_size()
	if tsize.x <= 0.0 or tsize.y <= 0.0:
		return s
	if uniform:
		var k: float = min(size.x / tsize.x, size.y / tsize.y)
		s.scale = Vector2(k, k)
	else:
		s.scale = Vector2(size.x / tsize.x, size.y / tsize.y)
	return s


# Filled circle, generated at runtime. Used by figure.gd for heads, eyes and shadows.
static func circle_texture(color: Color, radius: int) -> ImageTexture:
	var d := radius * 2
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := radius - 0.5
	var rr := (radius - 0.5) * (radius - 0.5)
	for y in d:
		for x in d:
			var dx := x - c
			var dy := y - c
			if dx * dx + dy * dy <= rr:
				img.set_pixel(x, y, color)
	return ImageTexture.create_from_image(img)


# Convex-ish polygon helper for the hand-drawn shapes (pants, hair spikes).
static func polygon(points: PackedVector2Array, color: Color, parent: Node) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = points
	p.color = color
	parent.add_child(p)
	return p


# Scales a point ring outward from its centroid — used to draw a black
# silhouette slightly larger behind a fill, which is how the reference art
# gets its heavy ink outline.
static func expand(points: PackedVector2Array, amount: float) -> PackedVector2Array:
	var c := Vector2.ZERO
	for pt in points:
		c += pt
	c /= float(points.size())
	var out := PackedVector2Array()
	for pt in points:
		var d := pt - c
		out.append(pt + (d.normalized() if d.length() > 0.001 else Vector2.ZERO) * amount)
	return out
