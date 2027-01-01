extends CanvasLayer

const Util = preload("res://util.gd")

# Fortnite-shaped HUD, mapped onto THE LAST PIXEL:
#
#   bottom centre  health + shield bars, segmented, numbers on the right
#   top centre     the storm timer becomes the DELETION countdown and its bar
#   top right      materials become recovered MEMORY fragments
#   top left       match info becomes the act name and its file path
#   bottom right   the weapon hotbar becomes the ability slots, with keybinds
#                  and a cooldown wipe over each
#   centre         subtitles, act banners, and the full-screen memory flash

@export var heart_full_texture: Texture2D
@export var heart_empty_texture: Texture2D

const PANEL := Color(0.05, 0.06, 0.09, 0.72)
const EDGE := Color(0.55, 0.62, 0.75, 0.55)
const HEALTH := Color(0.42, 0.86, 0.35)
const SHIELD := Color(0.35, 0.72, 0.98)
const DANGER := Color(0.95, 0.25, 0.25)
const GOLD := Color(1.0, 0.72, 0.18)
const TEXT := Color(0.94, 0.96, 1.0)
const DIM := Color(0.66, 0.71, 0.82)

var joystick: Control
var _touch := false

var _root: Control
var _hp_fill: ColorRect
var _hp_label: Label
var _shield_fill: ColorRect
var _shield_label: Label
var _clock: Label
var _delete_pct: Label
var _delete_fill: ColorRect
var _act_label: Label
var _path_label: Label
var _purged: Label
var _mem_slots: Array = []
var _slots: Array = []          # ability slots: { root, wipe, key, name }
var _subtitle: Label
var _sub_timer: float = 0.0
var _banner: Label
var _flash: ColorRect
var _flash_title: Label
var _flash_line: Label
var _flash_after: Label
var _boss_box: Control
var _boss_fill: ColorRect
var _boss_label: Label
var _overlay: ColorRect
var _ov_title: Label
var _ov_sub: Label


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_top_left()
	_build_top_centre()
	_build_top_right()
	_build_bottom_bars()
	_build_hotbar()
	_build_boss_bar()
	_build_centre_text()
	_build_overlay()
	_build_touch()


# ------------------------------------------------------------- primitives ----

func _panel(parent: Control, pos: Vector2, size: Vector2) -> Control:
	var p := Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = PANEL
	box.border_color = EDGE
	box.set_border_width_all(2)
	box.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel", box)
	p.position = pos
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _label(parent: Control, text: String, pos: Vector2, size: int,
		color: Color = TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _rect(parent: Control, pos: Vector2, size: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


# ------------------------------------------------------------------ panels ----

func _build_top_left() -> void:
	var holder := Control.new()
	holder.position = Vector2(24, 18)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)

	_act_label = _label(holder, "", Vector2(0, 0), 22, TEXT)
	_path_label = _label(holder, "", Vector2(0, 28), 15, DIM)
	_purged = _label(holder, "PURGED  0", Vector2(0, 52), 16, GOLD)


func _build_top_centre() -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_CENTER_TOP)
	holder.position = Vector2(0, 16)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)

	_panel(holder, Vector2(-150, 0), Vector2(300, 56))
	_label(holder, "HARD DRIVE CLEANUP", Vector2(-150, 4), 13, DIM, HORIZONTAL_ALIGNMENT_CENTER) \
		.size.x = 300
	_clock = _label(holder, "20:00", Vector2(-150, 20), 26, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_clock.size.x = 300
	_delete_pct = _label(holder, "0%", Vector2(96, 24), 18, DANGER)

	var bg := _rect(holder, Vector2(-150, 58), Vector2(300, 7), Color(1, 1, 1, 0.14))
	_delete_fill = _rect(bg, Vector2.ZERO, Vector2(0, 7), DANGER)


func _build_top_right() -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	holder.position = Vector2(-268, 18)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)

	_label(holder, "MEMORIES RECOVERED", Vector2(0, 0), 13, DIM)
	var names := ["RING", "DRAWING", "HOME"]
	for i in 3:
		var slot := _panel(holder, Vector2(i * 84, 20), Vector2(76, 52))
		var icon := _rect(slot, Vector2(8, 8), Vector2(20, 20), Color(1, 1, 1, 0.18))
		var name_l := _label(slot, names[i], Vector2(0, 32), 12, DIM, HORIZONTAL_ALIGNMENT_CENTER)
		name_l.size.x = 76
		_mem_slots.append({ "icon": icon, "name": name_l })


func _build_bottom_bars() -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	holder.position = Vector2(240, -86)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)

	# Shield (the memory buffer) sits above health, exactly as in Fortnite.
	var s_bg := _rect(holder, Vector2(-200, 0), Vector2(360, 14), Color(0, 0, 0, 0.55))
	_shield_fill = _rect(s_bg, Vector2(2, 2), Vector2(0, 10), SHIELD)
	_shield_label = _label(holder, "0", Vector2(170, -3), 17, SHIELD)

	var h_bg := _rect(holder, Vector2(-200, 18), Vector2(360, 20), Color(0, 0, 0, 0.55))
	_hp_fill = _rect(h_bg, Vector2(2, 2), Vector2(356, 16), HEALTH)
	_hp_label = _label(holder, "100", Vector2(170, 17), 20, TEXT)


func _build_hotbar() -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	holder.position = Vector2(-24, -24)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)

	var defs := [
		{ "key": "LMB", "name": "SLASH" },
		{ "key": "HOLD", "name": "CHARGE" },
		{ "key": "RMB", "name": "THROW" },
		{ "key": "SPACE", "name": "DBL JUMP" },
		{ "key": "SHIFT", "name": "DASH" },
		{ "key": "E", "name": "RECALL" },
	]
	var w := 84.0
	for i in defs.size():
		var x := -(defs.size() - i) * (w + 6.0)
		var slot := _panel(holder, Vector2(x, -70), Vector2(w, 70))
		var key := _label(slot, defs[i]["key"], Vector2(0, 6), 15, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
		key.size.x = w
		var nm := _label(slot, defs[i]["name"], Vector2(0, 44), 11, DIM, HORIZONTAL_ALIGNMENT_CENTER)
		nm.size.x = w
		# A dark wipe that shrinks upward as the cooldown expires.
		var wipe := _rect(slot, Vector2(0, 0), Vector2(w, 0), Color(0, 0, 0, 0.62))
		_slots.append({ "wipe": wipe, "h": 70.0, "w": w })


func _build_boss_bar() -> void:
	_boss_box = Control.new()
	_boss_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_box.position = Vector2(0, 140)
	_boss_box.visible = false
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_boss_box)

	_boss_label = _label(_boss_box, "SYSTEM PURGE SENTINEL", Vector2(-280, -22), 17, DANGER,
		HORIZONTAL_ALIGNMENT_CENTER)
	_boss_label.size.x = 560
	var bg := _rect(_boss_box, Vector2(-280, 0), Vector2(560, 16), Color(0, 0, 0, 0.6))
	_boss_fill = _rect(bg, Vector2(2, 2), Vector2(556, 12), DANGER)


func _build_centre_text() -> void:
	_subtitle = _label(_root, "", Vector2(0, 0), 22, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_subtitle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_subtitle.offset_top = -150
	_subtitle.offset_bottom = -118

	_banner = _label(_root, "", Vector2(0, 0), 54, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -500
	_banner.offset_right = 500
	_banner.offset_top = 190
	_banner.modulate.a = 0.0

	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.visible = false
	_root.add_child(_flash)

	_flash_title = _label(_flash, "", Vector2(0, 0), 30, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_flash_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_flash_title.offset_left = -500
	_flash_title.offset_right = 500
	_flash_title.offset_top = 230

	_flash_line = _label(_flash, "", Vector2(0, 0), 38, Color(0.06, 0.06, 0.08),
		HORIZONTAL_ALIGNMENT_CENTER)
	_flash_line.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_flash_line.offset_left = -560
	_flash_line.offset_right = 560
	_flash_line.offset_top = 280

	_flash_after = _label(_flash, "", Vector2(0, 0), 22, Color(0.20, 0.20, 0.24),
		HORIZONTAL_ALIGNMENT_CENTER)
	_flash_after.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_flash_after.offset_left = -560
	_flash_after.offset_right = 560
	_flash_after.offset_top = 344


func _build_overlay() -> void:
	_overlay = ColorRect.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0.02, 0.02, 0.04, 0.88)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.visible = false
	_root.add_child(_overlay)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 20)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(box)

	_ov_title = Label.new()
	_ov_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ov_title.add_theme_font_size_override("font_size", 62)
	_ov_title.add_theme_color_override("font_color", TEXT)
	box.add_child(_ov_title)

	_ov_sub = Label.new()
	_ov_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ov_sub.add_theme_font_size_override("font_size", 22)
	_ov_sub.add_theme_color_override("font_color", DIM)
	box.add_child(_ov_sub)


func _build_touch() -> void:
	_touch = DisplayServer.is_touchscreen_available()
	joystick = load("res://joystick.gd").new()
	joystick.visible = _touch
	_root.add_child(joystick)
	if not _touch:
		return
	_touch_button("jump", Vector2(-150, -300), 52, Color(0.42, 0.72, 1.0, 0.20))
	_touch_button("attack", Vector2(-286, -250), 44, Color(1.0, 0.52, 0.45, 0.20))
	_touch_button("dash", Vector2(-150, -420), 38, Color(0.75, 0.55, 1.0, 0.20))
	_touch_button("recall", Vector2(-286, -400), 38, Color(1.0, 0.82, 0.30, 0.20))


func _touch_button(action: String, offset: Vector2, radius: int, color: Color) -> void:
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)
	var b := TouchScreenButton.new()
	b.texture_normal = Util.circle_texture(color, radius)
	b.action = action
	b.position = offset
	holder.add_child(b)


# --------------------------------------------------------------------- API ----

func set_hp(hp: int, max_hp: int) -> void:
	var t := clampf(float(hp) / maxf(float(max_hp), 1.0), 0.0, 1.0)
	_hp_fill.size.x = 356.0 * t
	_hp_fill.color = HEALTH if t > 0.34 else DANGER
	_hp_label.text = str(int(round(t * 100.0)))


# The shield doubles as the charge meter: winding up a heavy swing fills it.
func set_charge(t: float) -> void:
	_shield_fill.size.x = 356.0 * clampf(t, 0.0, 1.0)
	_shield_label.text = str(int(round(clampf(t, 0.0, 1.0) * 100.0)))


func set_act(name: String, path: String) -> void:
	_act_label.text = name
	_path_label.text = path


func set_timer(text: String, percent: float) -> void:
	_clock.text = text
	_delete_pct.text = "%d%%" % int(round(percent * 100.0))
	_delete_fill.size.x = 300.0 * clampf(percent, 0.0, 1.0)
	if percent > 0.8:
		_clock.add_theme_color_override("font_color", DANGER)


func set_memories(n: int) -> void:
	for i in _mem_slots.size():
		var got := i < n
		_mem_slots[i]["icon"].color = GOLD if got else Color(1, 1, 1, 0.18)
		_mem_slots[i]["name"].add_theme_color_override("font_color", TEXT if got else DIM)


func set_purged(n: int) -> void:
	_purged.text = "PURGED  %d" % n


# slot order matches the hotbar: 0 slash, 1 charge, 2 jump, 3 dash, 4 recall.
func set_cooldown(slot: int, t: float) -> void:
	if slot < 0 or slot >= _slots.size():
		return
	var s: Dictionary = _slots[slot]
	s["wipe"].size = Vector2(s["w"], s["h"] * clampf(t, 0.0, 1.0))


func subtitle(text: String, seconds: float = 3.5) -> void:
	_subtitle.text = text
	_subtitle.modulate.a = 1.0
	_sub_timer = seconds


func banner(text: String) -> void:
	_banner.text = text
	_banner.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.7)


# The memory flash: the screen whites out, the line lands, then it fades back.
func memory_flash(title: String, line: String, after: String) -> void:
	_flash.visible = true
	_flash.color = Color(1, 1, 1, 0)
	_flash_title.text = title
	_flash_line.text = line
	_flash_after.text = after
	for l in [_flash_title, _flash_line, _flash_after]:
		l.modulate.a = 0.0

	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.94, 0.18)
	tw.tween_property(_flash_title, "modulate:a", 1.0, 0.25)
	tw.tween_property(_flash_line, "modulate:a", 1.0, 0.35)
	tw.tween_property(_flash_after, "modulate:a", 1.0, 0.35)
	tw.tween_interval(1.9)
	tw.tween_property(_flash, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func():
		_flash.visible = false
		_flash.modulate.a = 1.0)


func show_boss(name: String) -> void:
	_boss_box.visible = true
	_boss_label.text = name


func set_boss_hp(hp: int, max_hp: int) -> void:
	_boss_fill.size.x = 556.0 * clampf(float(hp) / maxf(float(max_hp), 1.0), 0.0, 1.0)


func hide_boss() -> void:
	_boss_box.visible = false


func show_overlay(title: String, sub: String) -> void:
	_ov_title.text = title
	_ov_sub.text = sub
	_overlay.visible = true
	joystick.visible = false
	joystick.release()


func hide_overlay() -> void:
	_overlay.visible = false
	joystick.visible = _touch


func _process(delta: float) -> void:
	if _sub_timer > 0.0:
		_sub_timer -= delta
		if _sub_timer <= 0.0:
			var tw := create_tween()
			tw.tween_property(_subtitle, "modulate:a", 0.0, 0.4)
