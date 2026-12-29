extends Node2D
## Draws the current level's holes: a deep shaft with a hazard-striped rim,
## a dim energy glow far below and sparks drifting down into the dark.

const RIM := 9.0
const C_DEEP := Color(0.012, 0.014, 0.035)
const C_WALL := Color("262c55")
const C_HAZ_A := Color("f2b33d")
const C_HAZ_B := Color("1b1f3a")

var _t := 0.0


func _ready() -> void:
	for h in Levels.holes():
		var p := CPUParticles2D.new()
		p.texture = Fx.t("dot")
		p.material = Fx.add_mat()
		p.amount = 10 if h.has("rect") and (h.rect as Rect2).size.x * (h.rect as Rect2).size.y < 15000 else 18
		p.lifetime = 1.6
		p.preprocess = 2.0
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		if h.has("rect"):
			var r: Rect2 = h.rect
			p.position = r.get_center()
			p.emission_rect_extents = r.size / 2.0 - Vector2(6, 6)
		else:
			p.position = h.c
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = h.r * 0.8
		p.gravity = Vector2.ZERO
		p.direction = Vector2.UP
		p.spread = 180
		p.initial_velocity_min = 4
		p.initial_velocity_max = 14
		p.scale_amount_min = 0.08
		p.scale_amount_max = 0.18
		var acc := Levels.data().accent as Color
		p.color_ramp = Fx._ramp([Color(acc, 0.0), Color(acc.lightened(0.3), 0.55), Color(acc, 0.0)])
		add_child(p)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var acc: Color = Levels.data().accent
	for h in Levels.holes():
		var outline := _outline(h, 0.0)
		# Raised rim with hazard stripes
		draw_colored_polygon(_outline(h, RIM + 3.0), Color(0, 0, 0, 0.35))
		draw_colored_polygon(_outline(h, RIM), C_WALL)
		_hazard(_outline(h, RIM * 0.5), RIM - 2.0)
		draw_polyline(_closed(_outline(h, RIM)), Color(1, 1, 1, 0.10), 2.0, true)
		# The shaft: dark, with walls fading into it
		draw_colored_polygon(outline, C_DEEP)
		for i in 6:
			var k := float(i) / 6.0
			draw_polyline(_closed(_outline(h, -3.0 - i * 4.0)), Color(C_WALL, 0.55 * (1.0 - k)), 5.0, true)
		# Far-below energy glow
		var pulse := 0.5 + 0.5 * sin(_t * 1.7 + (h.c.x if h.has("c") else h.rect.position.x) * 0.01)
		var inner := _outline(h, -18.0)
		if inner.size() >= 3:
			draw_colored_polygon(inner, Color(acc, 0.05 + 0.04 * pulse))
		var core := _outline(h, -30.0)
		if core.size() >= 3:
			draw_colored_polygon(core, Color(acc, 0.04 + 0.05 * pulse))
		# Lit top lip
		draw_polyline(_closed(outline), Color(acc.lightened(0.4), 0.55), 2.0, true)


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	if out.size() > 0:
		out.append(out[0])
	return out


## Shape outline grown (grow > 0) or shrunk (grow < 0). Empty when shrunk away.
func _outline(h: Dictionary, grow: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if h.has("rect"):
		var r: Rect2 = (h.rect as Rect2).grow(grow)
		if r.size.x <= 2.0 or r.size.y <= 2.0:
			return pts
		var rad := clampf(10.0 + grow, 2.0, minf(r.size.x, r.size.y) / 2.0)
		var corners := [[r.end - Vector2(rad, rad), 0.0], [Vector2(r.position.x + rad, r.end.y - rad), PI / 2.0],
			[r.position + Vector2(rad, rad), PI], [Vector2(r.end.x - rad, r.position.y + rad), PI * 1.5]]
		for c in corners:
			for i in 7:
				pts.append(c[0] + Vector2.from_angle(c[1] + PI / 2.0 * i / 6.0) * rad)
	else:
		var rr: float = h.r + grow
		if rr <= 2.0:
			return pts
		for i in 64:
			pts.append(h.c + Vector2.from_angle(TAU * i / 64.0) * rr)
	return pts


## Alternating amber / dark dashes along a closed path.
func _hazard(path: PackedVector2Array, width: float) -> void:
	if path.size() < 2:
		return
	var dash := 16.0
	var acc_len := 0.0
	for i in path.size():
		var a := path[i]
		var b := path[(i + 1) % path.size()]
		var seg := a.distance_to(b)
		var done := 0.0
		while done < seg:
			var cell := int(floor((acc_len + done) / dash))
			var step := minf(seg - done, dash - fmod(acc_len + done, dash))
			var p0 := a.lerp(b, done / seg)
			var p1 := a.lerp(b, (done + step) / seg)
			draw_line(p0, p1, C_HAZ_A if cell % 2 == 0 else C_HAZ_B, width)
			done += step
		acc_len += seg
