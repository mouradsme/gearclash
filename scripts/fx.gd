class_name Fx
extends RefCounted
## Visual effect helpers: particle bursts, shock rings, damage numbers.

static var _add_mat: CanvasItemMaterial
static var _cache := {}


static func add_mat() -> CanvasItemMaterial:
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_mat


static func t(n: String) -> Texture2D:
	if not _cache.has(n):
		_cache[n] = load("res://assets/fx/%s.svg" % n)
	return _cache[n]


static func _ramp(cols: Array) -> Gradient:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cs := PackedColorArray()
	for i in cols.size():
		offs.append(float(i) / max(1, cols.size() - 1))
		cs.append(cols[i])
	g.offsets = offs
	g.colors = cs
	return g


static func _alpha_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(0.6, 0.7))
	c.add_point(Vector2(1, 0))
	return c


## Generic one-shot burst.
static func burst(parent: Node, pos: Vector2, color: Color, amount: int = 16, speed: float = 260.0,
		life: float = 0.45, scale: float = 0.35, texture: String = "dot", spread: float = 180.0,
		dir: Vector2 = Vector2.RIGHT, additive: bool = true, damping: float = 400.0) -> void:
	if parent == null:
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.texture = t(texture)
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.damping_min = damping * 0.5
	p.damping_max = damping
	p.scale_amount_min = scale * 0.5
	p.scale_amount_max = scale
	p.scale_amount_curve = _alpha_curve()
	if texture == "spark":
		p.particle_flag_align_y = true
	p.color_ramp = _ramp([color.lightened(0.6), color, Color(color, 0.0)])
	if additive:
		p.material = add_mat()
	parent.add_child(p)
	p.emitting = true
	p.get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)


static func sparks(parent: Node, pos: Vector2, color: Color, dir: Vector2 = Vector2.RIGHT, amount: int = 10) -> void:
	burst(parent, pos, color, amount, 520.0, 0.28, 0.55, "spark", 55.0, dir, true, 900.0)


static func explosion(parent: Node, pos: Vector2, color: Color, big: bool = false) -> void:
	var k := 1.8 if big else 1.0
	burst(parent, pos, Color("ffd27a"), int(14 * k), 300.0 * k, 0.5, 1.1 * k, "soft", 180.0)
	burst(parent, pos, color, int(18 * k), 420.0 * k, 0.6, 0.45, "spark", 180.0, Vector2.RIGHT, true, 700.0)
	burst(parent, pos, Color(0.25, 0.27, 0.4), int(10 * k), 160.0 * k, 0.9 if big else 0.6, 1.4 * k, "soft", 180.0, Vector2.RIGHT, false, 200.0)
	ring(parent, pos, color, 40.0 * k, 160.0 * k, 0.4)
	flash(parent, pos, Color("fff3c4"), 140.0 * k, 0.18)


## Expanding shock ring.
static func ring(parent: Node, pos: Vector2, color: Color, from_r: float, to_r: float, time: float = 0.35, width_alpha: float = 1.0) -> void:
	if parent == null:
		return
	var s := Sprite2D.new()
	s.texture = t("ring")
	s.material = add_mat()
	s.position = pos
	s.modulate = Color(color, width_alpha)
	var base := 256.0 / 2.0
	s.scale = Vector2.ONE * (from_r / base)
	parent.add_child(s)
	var tw := s.create_tween().set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE * (to_r / base), time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, time).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(s.queue_free)


## Quick additive light flash.
static func flash(parent: Node, pos: Vector2, color: Color, radius: float, time: float = 0.15) -> void:
	if parent == null:
		return
	var s := Sprite2D.new()
	s.texture = t("soft")
	s.material = add_mat()
	s.position = pos
	s.modulate = color
	s.scale = Vector2.ONE * (radius / 32.0)
	parent.add_child(s)
	var tw := s.create_tween()
	tw.tween_property(s, "modulate:a", 0.0, time)
	tw.tween_callback(s.queue_free)


static func damage_number(parent: Node, pos: Vector2, amount: int, color: Color) -> void:
	if parent == null:
		return
	var l := UI.label(str(amount), 26 if amount < 20 else 34, color, UI.title_font(), 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(80, 40)
	l.pivot_offset = Vector2(40, 20)
	l.position = pos - Vector2(40, 50) + Vector2(randf_range(-14, 14), 0)
	l.z_index = 50
	l.scale = Vector2.ONE * 0.4
	parent.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE * 1.15, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector2.ONE, 0.08)
	tw.parallel().tween_property(l, "position:y", l.position.y - 46, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.25)
	tw.tween_callback(l.queue_free)


static func floating_text(parent: Node, pos: Vector2, text: String, color: Color, size: int = 22) -> void:
	var l := UI.label(text, size, color, UI.title_font(), 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(240, 40)
	l.position = pos - Vector2(120, 70)
	l.z_index = 50
	parent.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 30, 0.9).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.4)
	tw.tween_callback(l.queue_free)
