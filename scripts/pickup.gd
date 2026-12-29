extends Node2D
## A power-up token hovering over its pad. Visual only: the server decides
## when one spawns and who takes it.

var pid := 0
var kind := "heal"
var color := Color.WHITE
var _t := 0.0
var glow: Sprite2D


func setup(p_pid: int, p_kind: String, pos: Vector2) -> void:
	pid = p_pid
	kind = p_kind
	position = pos
	color = GC.PICKUPS[kind].color


func _ready() -> void:
	_t = randf() * TAU
	glow = Sprite2D.new()
	glow.texture = Fx.t("soft")
	glow.material = Fx.add_mat()
	glow.modulate = Color(color, 0.45)
	glow.scale = Vector2.ONE * 1.5
	add_child(glow)
	scale = Vector2.ZERO
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_t += delta
	glow.modulate.a = 0.35 + 0.15 * sin(_t * 3.0)
	queue_redraw()


func _draw() -> void:
	var bob := sin(_t * 2.6) * 4.0
	# Shadow on the floor
	draw_set_transform(Vector2(0, 16), 0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 17.0 - bob * 0.4, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2(0, -6 + bob), 0, Vector2.ONE)
	# Spinning dashed ring
	for i in 8:
		var a := _t * 1.4 + i * TAU / 8.0
		draw_arc(Vector2.ZERO, 27.0, a, a + TAU / 16.0, 6, Color(color, 0.75), 2.5, true)
	# Hex token
	var hex := PackedVector2Array()
	for i in 6:
		hex.append(Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * 19.0)
	draw_colored_polygon(hex, GC.C_PANEL)
	var inner := PackedVector2Array()
	for i in 6:
		inner.append(Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * 15.0)
	draw_colored_polygon(inner, Color(color.darkened(0.55), 0.95))
	hex.append(hex[0])
	draw_polyline(hex, color, 3.0, true)
	draw_icon(self, kind, Vector2.ZERO, 9.0, Color.WHITE)
	# Glint
	draw_line(Vector2(-11, -8), Vector2(-5, -12), Color(1, 1, 1, 0.5), 2.0, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Draws a pickup's symbol centred on c, about 2*s across.
static func draw_icon(ci: CanvasItem, k: String, c: Vector2, s: float, col: Color) -> void:
	match k:
		"heal":
			var t := s * 0.36
			ci.draw_rect(Rect2(c + Vector2(-t, -s), Vector2(t * 2.0, s * 2.0)), col)
			ci.draw_rect(Rect2(c + Vector2(-s, -t), Vector2(s * 2.0, t * 2.0)), col)
		"reset":
			# Circular arrow
			ci.draw_arc(c, s * 0.78, -PI * 0.15, PI * 1.45, 18, col, s * 0.3, true)
			var tip := c + Vector2.from_angle(-PI * 0.15) * s * 0.78
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-s * 0.55, -s * 0.05), tip + Vector2(s * 0.3, -s * 0.05),
				tip + Vector2(-s * 0.1, s * 0.6)]), col)
		"power":
			# Double chevron up
			for i in 2:
				var y := c.y + s * 0.55 - i * s * 0.75
				ci.draw_polyline(PackedVector2Array([Vector2(c.x - s * 0.8, y), Vector2(c.x, y - s * 0.65), Vector2(c.x + s * 0.8, y)]),
					col, s * 0.32, true)
		"armor":
			# Shield crest
			var pts := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.85, -s * 0.62), c + Vector2(s * 0.7, s * 0.25),
				c + Vector2(0, s), c + Vector2(-s * 0.7, s * 0.25), c + Vector2(-s * 0.85, -s * 0.62)])
			ci.draw_colored_polygon(pts, col)
			ci.draw_line(c + Vector2(0, -s * 0.6), c + Vector2(0, s * 0.6), Color(GC.C_INK, 0.6), maxf(1.0, s * 0.18))
