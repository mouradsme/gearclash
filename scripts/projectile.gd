class_name Projectile
extends Node2D
## A bolt or orb. Moves the same way on every peer; only the server decides hits.

var pid := 0
var kind := "bolt"
var owner_id := 0
var vel := Vector2.ZERO
var life := 1.0
var radius := 6.0
var color := Color.WHITE
var game: Node
var dead := false
var spr: Sprite2D
var trail: Line2D
var _t := 0.0


func setup(p_pid: int, p_kind: String, p_owner: int, pos: Vector2, dir: Vector2, col: Color) -> void:
	pid = p_pid
	kind = p_kind
	owner_id = p_owner
	position = pos
	color = col
	var a: Dictionary = GC.bot("zip" if kind == "bolt" else "volta").attack
	vel = dir.normalized() * a.speed
	life = a.life
	radius = 6.0 if kind == "bolt" else 12.0


func _ready() -> void:
	trail = Line2D.new()
	trail.top_level = true
	trail.width = 10.0 if kind == "bolt" else 18.0
	trail.default_color = Color(color, 0.5)
	var wc := Curve.new()
	wc.add_point(Vector2(0, 0))
	wc.add_point(Vector2(1, 1))
	trail.width_curve = wc
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(color, 0.0), Color(color.lightened(0.3), 0.7)])
	trail.gradient = g
	trail.material = Fx.add_mat()
	trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(trail)
	var glow := Sprite2D.new()
	glow.texture = Fx.t("soft")
	glow.material = Fx.add_mat()
	glow.modulate = Color(color, 0.55)
	glow.scale = Vector2.ONE * (0.9 if kind == "bolt" else 1.6)
	add_child(glow)
	spr = Sprite2D.new()
	spr.texture = Fx.t(kind)
	spr.material = Fx.add_mat()
	spr.modulate = color.lightened(0.35)
	spr.scale = Vector2.ONE * (0.6 if kind == "bolt" else 0.75)
	spr.rotation = vel.angle()
	add_child(spr)


func _physics_process(delta: float) -> void:
	if dead:
		return
	_t += delta
	position += vel * delta
	life -= delta
	if kind == "orb":
		spr.scale = Vector2.ONE * (0.7 + 0.1 * sin(_t * 30.0))
		spr.rotation += delta * 8.0
	trail.add_point(global_position)
	while trail.get_point_count() > (8 if kind == "bolt" else 12):
		trail.remove_point(0)
	if multiplayer.is_server():
		game.server_projectile_step(self)
	elif GC.solid_at(position, 2.0) or life < -0.3:
		# Client: hide on walls right away; the server's message brings the impact effect.
		dead = true
		visible = false
		get_tree().create_timer(1.0).timeout.connect(queue_free)
