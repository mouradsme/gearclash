extends Node2D
## Samples the local player's input from keyboard/mouse or the touch controls,
## and draws the touch aim indicators in the arena.

var touch: Node
var special_seq := 0
var _touch_special_seen := 0
var _using_mouse := true # keyboard/mouse player (switches off once touch is in use)


func _ready() -> void:
	z_index = 15


func _input(event: InputEvent) -> void:
	# Only a real click switches back to mouse aiming (a cursor resting over
	# the window must not steal control from the touch buttons)
	if event is InputEventMouseButton and event.pressed:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			_using_mouse = true
			if touch:
				touch.in_use = false


func _touch_on() -> bool:
	return touch != null and touch.active and touch.in_use


func sample(bot: Bot, allow: bool) -> Dictionary:
	var mv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var aim := bot.aim
	var attack := false
	var touch_on := _touch_on()
	if touch_on:
		if touch.move.length() > 0.0:
			mv = touch.move
		if touch.attacking:
			attack = true
			aim = touch.aim_vec.angle() if touch.aim_vec.length() > 0.2 else _auto_aim(bot, mv, attack_reach(bot))
		elif touch.skill_aiming and touch.skill_aim.length() > 0.2:
			aim = touch.skill_aim.angle()
		elif mv.length() > 0.2:
			aim = mv.angle()
	elif _using_mouse:
		aim = (get_global_mouse_position() - bot.position).angle()
		attack = Input.is_action_pressed("attack")
	elif mv.length() > 0.2:
		aim = mv.angle()
	if Input.is_action_just_pressed("special"):
		special_seq += 1
	if touch and touch.special_count != _touch_special_seen:
		_touch_special_seen = touch.special_count
		special_seq += 1
		# Cast in the dragged direction, or auto-aim at the nearest enemy
		if touch.skill_dir.length() > 0.2:
			aim = touch.skill_dir.angle()
			if bot.bot_id == "zip":
				mv = touch.skill_dir.normalized()
		elif bot.bot_id != "zip" or mv.length() < 0.2:
			aim = _auto_aim(bot, mv, skill_reach(bot))
			if bot.bot_id == "zip":
				mv = Vector2.from_angle(aim)
	if not allow:
		mv = Vector2.ZERO
		attack = false
	return {"move": mv, "aim": aim, "attack": attack, "sseq": special_seq, "seq": 0}


static func attack_reach(bot: Bot) -> float:
	match bot.bot_id:
		"rivet":
			return 150.0
		"zip":
			return 520.0
	return 560.0


static func skill_reach(bot: Bot) -> float:
	match bot.bot_id:
		"rivet":
			return 200.0
		"zip":
			return 420.0
	return 380.0


## Angle towards the nearest enemy within reach (in sight preferred);
## otherwise the way we're moving, otherwise where we already face.
func _auto_aim(bot: Bot, mv: Vector2, reach: float) -> float:
	var game := get_parent()
	var best: Bot = null
	var best_d := INF
	if game and game.has_method("_enemies_of"):
		for o in game._enemies_of(bot):
			var d: float = bot.position.distance_to(o.position)
			if not GC.clear_line(bot.position, o.position):
				d += 250.0
			if d < reach + 250.0 and d < best_d and bot.position.distance_to(o.position) < reach:
				best_d = d
				best = o
	if best:
		return (best.position - bot.position).angle()
	if mv.length() > 0.2:
		return mv.angle()
	return bot.aim


func _process(_delta: float) -> void:
	queue_redraw()


## Aim indicators for the touch skill (and manual attack aim) under the bot.
func _draw() -> void:
	if not _touch_on():
		return
	var game := get_parent()
	var me: Bot = game.my_bot if game else null
	if me == null or not me.alive:
		return
	var col: Color = GC.C_RED if touch.skill_cancel else me.def.color.lightened(0.2)
	if touch.attacking and touch.aim_vec.length() > 0.2:
		var d: Vector2 = touch.aim_vec.normalized()
		draw_line(me.position + d * (me.def.radius + 8.0), me.position + d * minf(attack_reach(me), 260.0), Color(1, 1, 1, 0.35), 3.0, true)
	if not touch.skill_aiming:
		return
	var sp: Dictionary = me.def.special
	var dir: Vector2 = touch.skill_aim.normalized() if touch.skill_aim.length() > 0.2 else Vector2.from_angle(_auto_aim(me, Vector2.ZERO, skill_reach(me)))
	match me.bot_id:
		"rivet":
			draw_circle(me.position, sp.radius, Color(col, 0.14))
			draw_arc(me.position, sp.radius, 0, TAU, 64, Color(col, 0.8), 3.0, true)
		"zip":
			var end: Vector2 = me.position + dir * sp.dist
			var side: Vector2 = dir.orthogonal() * (me.def.radius + 4.0)
			draw_colored_polygon(PackedVector2Array([me.position + side, end + side, end - side, me.position - side]), Color(col, 0.16))
			draw_line(me.position, end, Color(col, 0.85), 3.0, true)
			draw_colored_polygon(PackedVector2Array([end + dir * 18.0, end + dir.orthogonal() * 14.0, end - dir.orthogonal() * 14.0]), Color(col, 0.9))
		"volta":
			var dist: float = sp.range
			var target: Vector2 = me.position + dir * dist
			while dist > 0.0 and GC.solid_at(target, 10.0):
				dist -= 10.0
				target = me.position + dir * dist
			draw_dashed_line(me.position, target, Color(col, 0.6), 3.0, 12.0, true)
			draw_circle(target, sp.radius, Color(col, 0.14))
			draw_arc(target, sp.radius, 0, TAU, 64, Color(col, 0.85), 3.0, true)
