extends Node2D
## Visual for Volta's Tesla Field: rotating rim, pulsing glow and crackling arcs.

var radius := 118.0
var life := 3.2
var color := Color("a47aff")
var _t := 0.0
var _arcs: Array = []
var _arc_t := 0.0
var rim: Sprite2D
var glow: Sprite2D


func _ready() -> void:
	glow = Sprite2D.new()
	glow.texture = Fx.t("soft")
	glow.material = Fx.add_mat()
	glow.modulate = Color(color, 0.35)
	glow.scale = Vector2.ONE * (radius / 32.0) * 1.1
	add_child(glow)
	rim = Sprite2D.new()
	rim.texture = Fx.t("field")
	rim.material = Fx.add_mat()
	rim.modulate = color.lightened(0.2)
	rim.scale = Vector2.ZERO
	add_child(rim)
	var tw := create_tween()
	tw.tween_property(rim, "scale", Vector2.ONE * (radius / 124.0), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_t += delta
	rim.rotation += delta * 1.4
	var fade := clampf((life - _t) / 0.4, 0.0, 1.0)
	modulate.a = fade
	glow.modulate.a = (0.28 + 0.1 * sin(_t * 12.0))
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = 0.07
		_arcs.clear()
		for i in 3:
			var a := randf() * TAU
			var r1 := randf_range(10.0, radius * 0.4)
			var r2 := randf_range(radius * 0.6, radius * 0.95)
			var pts := PackedVector2Array()
			var p0 := Vector2.from_angle(a) * r1
			var p1 := Vector2.from_angle(a + randf_range(-0.6, 0.6)) * r2
			for k in 7:
				var q := p0.lerp(p1, k / 6.0)
				if k > 0 and k < 6:
					q += Vector2(randf_range(-9, 9), randf_range(-9, 9))
				pts.append(q)
			_arcs.append(pts)
	queue_redraw()
	if _t >= life:
		queue_free()


func _draw() -> void:
	for pts in _arcs:
		draw_polyline(pts, Color(color.lightened(0.5), 0.35), 6.0, true)
		draw_polyline(pts, Color(1, 1, 1, 0.9), 2.0, true)
