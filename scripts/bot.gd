class_name Bot
extends CharacterBody2D
## A battle bot. The server simulates every bot; clients predict their own bot
## and smoothly follow the server for the others.

const FLASH_SHADER := preload("res://scripts/flash.gdshader")
const ACCEL := 2600.0
const PickupIcon := preload("res://scripts/pickup.gd")

var peer_id := 0
var bot_id := "rivet"
var def: Dictionary
var slot := 0
var team := 0
var color := Color.WHITE # player color (slot color, or team color in tag-team mode)
var gone := false # player disconnected
var pname := ""
var is_local := false # controlled from this machine
var is_ai := false

# Simulation state
var hp := 100.0
var max_hp := 100.0
var alive := true
var aim := 0.0
var move_vel := Vector2.ZERO
var knock := Vector2.ZERO
var cd_attack := 0.0
var cd_special := 0.0
var dash_time := 0.0
var dash_dir := Vector2.RIGHT
var shield := 0.0
var stun := 0.0
var slow := 0.0
var last_special_seq := 0
var barrier := 0.0 # energy shield: soaks damage before HP (only some chassis have one)
var max_barrier := 0.0
var barrier_delay := 0.0 # seconds until the shield starts recharging
var buff_power := 0.0 # seconds left of +50% damage
var buff_armor := 0.0 # seconds left of -50% damage taken
var last_hitter := 0 # who to credit if this bot falls into a hole
var last_hit_t := 0.0
# Actions mode
var skill_rounds := 0 # rounds until the skill can be planned again
var guard := false # braced this round
var airborne := false # mid-jump (server): no collisions, can't be hit
var hop_t := 0.0 # visual jump timer (every peer)
var barrel := 1
var dash_hit: Array = []

# Networking (client side)
var target_pos := Vector2.ZERO
var net_vel := Vector2.ZERO
var history := {} # seq -> predicted position

# Visuals
var base_spr: Sprite2D
var head_spr: Sprite2D
var shadow: Sprite2D
var overlay: Node2D
var name_label: Label
var thruster: CPUParticles2D
var mat: ShaderMaterial
var flash_amt := 0.0
var head_kick := 0.0
var shown_hp := 100.0
var shield_flash := 0.0
var _last_pos := Vector2.ZERO
var _vis_vel := Vector2.ZERO
var _t := 0.0
var game: Node


func setup(p_id: int, info: Dictionary, local: bool, mode: String = "ffa") -> void:
	team = int(info.get("team", 0)) % 2
	color = GC.player_color(info, mode)
	peer_id = p_id
	bot_id = info.bot
	def = GC.bot(bot_id)
	slot = info.slot
	pname = info.name
	is_ai = info.get("ai", false)
	is_local = local
	max_hp = def.hp
	hp = max_hp
	max_barrier = float(def.get("shield", 0))
	barrier = max_barrier
	shown_hp = hp
	name = str(p_id)


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 2
	collision_mask = 1 | 2
	var cs := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = def.radius
	cs.shape = circle
	add_child(cs)

	mat = ShaderMaterial.new()
	mat.shader = FLASH_SHADER

	shadow = Sprite2D.new()
	shadow.texture = GC.tex("res://assets/bots/shadow.svg")
	shadow.scale = Vector2.ONE * (def.radius * 2.6 / 128.0)
	shadow.position = Vector2(4, 8)
	add_child(shadow)

	var ring := Node2D.new()
	ring.draw.connect(_draw_ring.bind(ring))
	ring.name = "Ring"
	add_child(ring)

	if bot_id == "zip":
		thruster = CPUParticles2D.new()
		thruster.amount = 24
		thruster.lifetime = 0.35
		thruster.texture = Fx.t("soft")
		thruster.material = Fx.add_mat()
		thruster.local_coords = false
		thruster.spread = 20
		thruster.initial_velocity_min = 40
		thruster.initial_velocity_max = 90
		thruster.scale_amount_min = 0.25
		thruster.scale_amount_max = 0.45
		thruster.color_ramp = Fx._ramp([Color("ffffff"), Color("7cf6ff"), Color(0.3, 0.9, 1.0, 0.0)])
		add_child(thruster)

	var sc := art_scale()
	base_spr = Sprite2D.new()
	base_spr.texture = GC.base_tex(bot_id)
	base_spr.scale = Vector2.ONE * sc
	base_spr.material = mat
	add_child(base_spr)
	head_spr = Sprite2D.new()
	head_spr.texture = GC.head_tex(bot_id)
	head_spr.scale = Vector2.ONE * sc
	head_spr.material = mat
	add_child(head_spr)

	overlay = Node2D.new()
	overlay.z_index = 20
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	name_label = UI.label(pname, 15, color.lerp(Color.WHITE, 0.6), UI.bold_font(), 6)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.size = Vector2(160, 22)
	name_label.position = Vector2(-80, -def.radius - 46)
	overlay.add_child(name_label)

	target_pos = position
	_last_pos = position
	aim = 0.0 if slot == 0 else PI
	base_spr.rotation = aim
	head_spr.rotation = aim


# ------------------------------------------------------------------ simulation
func step_move(delta: float, mv: Vector2) -> void:
	if not alive:
		return
	if stun > 0.0:
		mv = Vector2.ZERO
	var spd: float = def.speed * (1.0 - slow)
	if dash_time > 0.0:
		dash_time -= delta
		velocity = dash_dir * (def.special.dist / def.special.time)
		collision_mask = 1
		if dash_time <= 0.0:
			collision_mask = 1 | 2
			move_vel = dash_dir * spd
	else:
		move_vel = move_vel.move_toward(mv.limit_length(1.0) * spd, ACCEL * delta)
		velocity = move_vel + knock
	knock = knock.move_toward(Vector2.ZERO, 2400.0 * delta)
	move_and_slide()


func tick_timers(delta: float) -> void:
	cd_attack = maxf(0.0, cd_attack - delta)
	cd_special = maxf(0.0, cd_special - delta)
	shield = maxf(0.0, shield - delta)
	stun = maxf(0.0, stun - delta)
	tick_buffs(delta)
	last_hit_t = maxf(0.0, last_hit_t - delta)
	if max_barrier > 0.0 and alive:
		barrier_delay = maxf(0.0, barrier_delay - delta)
		if barrier_delay <= 0.0:
			barrier = minf(max_barrier, barrier + GC.SHIELD_REGEN * delta)


func tick_buffs(delta: float) -> void:
	buff_power = maxf(0.0, buff_power - delta)
	buff_armor = maxf(0.0, buff_armor - delta)


func start_dash(dir: Vector2) -> void:
	dash_dir = dir.normalized() if dir.length() > 0.1 else Vector2.from_angle(aim)
	dash_time = def.special.time
	dash_hit.clear()


func is_invulnerable() -> bool:
	return shield > 0.0 or dash_time > 0.0 or not alive or airborne


func set_air(v: bool) -> void:
	airborne = v
	collision_layer = 0 if v else 2
	collision_mask = 0 if v else (1 | 2)


## Start the visual hop (all peers); position itself comes from the server.
func hop() -> void:
	hop_t = GC.JUMP_TIME


func flags() -> int:
	return int(alive) | (int(dash_time > 0.0) << 1) | (int(shield > 0.0) << 2) | (int(stun > 0.0) << 3)


func set_alive(v: bool) -> void:
	alive = v
	visible = v
	collision_layer = 2 if v else 0
	collision_mask = (1 | 2) if v else 0
	if v:
		hp = max_hp
		shown_hp = hp
		barrier = max_barrier
		barrier_delay = 0.0
		buff_power = 0.0
		buff_armor = 0.0
		last_hitter = 0
		last_hit_t = 0.0
		knock = Vector2.ZERO
		move_vel = Vector2.ZERO
		dash_time = 0.0
		stun = 0.0
		guard = false
		airborne = false
		hop_t = 0.0
		history.clear()


# ------------------------------------------------------------------ client sync
func apply_snapshot(pos: Vector2, a: float, h: float, f: int, cds: float, vel: Vector2, ack: int, bar: float) -> void:
	var was_alive := alive
	var now_alive := (f & 1) == 1
	if now_alive != was_alive:
		set_alive(now_alive)
		position = pos
		target_pos = pos
	hp = h
	barrier = bar
	cd_special = cds
	shield = 1.0 if (f & 4) else 0.0
	stun = 1.0 if (f & 8) else 0.0
	net_vel = vel
	if is_local and not multiplayer.is_server() and not game.actions:
		_reconcile(pos, ack, (f & 2) != 0)
	else:
		target_pos = pos
		aim = a
		if (f & 2) and dash_time <= 0.0:
			dash_time = 0.05


func _reconcile(server_pos: Vector2, ack: int, dashing: bool) -> void:
	if not history.has(ack):
		if position.distance_to(server_pos) > 140.0:
			position = server_pos
		return
	var err: Vector2 = server_pos - history[ack]
	for k in history.keys():
		if k <= ack:
			history.erase(k)
	if err.length() > 160.0:
		position += err
		history.clear()
	elif err.length() > 1.0:
		var c := err * (0.5 if dashing else 0.3)
		position += c
		for k in history.keys():
			history[k] += c


# ------------------------------------------------------------------ visuals
func _process(delta: float) -> void:
	_t += delta
	if not multiplayer.is_server() and (not is_local or game.actions):
		# Smoothly follow server state for remote bots
		target_pos += net_vel * delta
		position = position.lerp(target_pos, 1.0 - exp(-18.0 * delta))
		if position.distance_to(target_pos) > 200.0:
			position = target_pos
		dash_time = maxf(0.0, dash_time - delta)
	if not multiplayer.is_server():
		tick_buffs(delta)
	shield_flash = move_toward(shield_flash, 0.0, delta * 3.0)
	_vis_vel = _vis_vel.lerp((position - _last_pos) / maxf(delta, 0.001), 0.3)
	_last_pos = position

	if _vis_vel.length() > 30.0:
		base_spr.rotation = lerp_angle(base_spr.rotation, _vis_vel.angle(), 1.0 - exp(-12.0 * delta))
	head_spr.rotation = lerp_angle(head_spr.rotation, aim, 1.0 - exp(-30.0 * delta))
	head_kick = move_toward(head_kick, 0.0, 70.0 * delta)
	head_spr.position = Vector2.from_angle(head_spr.rotation) * head_kick
	var bob := sin(_t * 9.0) * 0.02 if _vis_vel.length() > 30.0 else sin(_t * 3.0) * 0.012
	head_spr.scale = Vector2.ONE * art_scale() * (1.0 + bob)
	# Jump arc: sprites rise and grow, the shadow stays on the floor and shrinks
	var lift := 0.0
	if hop_t > 0.0:
		hop_t = maxf(0.0, hop_t - delta)
		lift = sin(PI * (1.0 - hop_t / GC.JUMP_TIME))
		if hop_t <= 0.0 and game:
			game.land_fx(self)
	base_spr.scale = Vector2.ONE * art_scale() * (1.0 + 0.32 * lift)
	head_spr.scale *= 1.0 + 0.32 * lift
	base_spr.position.y = -34.0 * lift
	head_spr.position.y += -34.0 * lift
	shadow.modulate.a = 1.0 - 0.5 * lift
	if bot_id == "volta":
		base_spr.position = Vector2(0, sin(_t * 4.0) * 1.5 - 34.0 * lift)
		shadow.scale = Vector2.ONE * (def.radius * 2.6 / 128.0) * (1.0 - sin(_t * 4.0) * 0.04)
	if thruster:
		thruster.emitting = _vis_vel.length() > 40.0 and visible
		thruster.position = Vector2.from_angle(base_spr.rotation) * -def.radius
		thruster.direction = Vector2.from_angle(base_spr.rotation + PI)

	flash_amt = move_toward(flash_amt, 0.0, delta * 6.0)
	mat.set_shader_parameter("flash", flash_amt)
	var dash_alpha := 0.55 if dash_time > 0.0 else 1.0
	base_spr.modulate.a = dash_alpha
	head_spr.modulate.a = dash_alpha
	shown_hp = move_toward(shown_hp, hp, delta * 120.0)
	overlay.queue_redraw()
	get_node("Ring").queue_redraw()


func _draw_ring(n: Node2D) -> void:
	var col: Color = color
	var r: float = def.radius + 9.0
	n.draw_circle(Vector2.ZERO, r, Color(col, 0.10))
	n.draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(col, 0.75 if is_local else 0.5), 3.0, true)
	# aim chevron
	var a := head_spr.rotation if head_spr else aim
	var tip := Vector2.from_angle(a) * (r + 12.0)
	var l := Vector2.from_angle(a + 2.6) * 9.0
	var rr := Vector2.from_angle(a - 2.6) * 9.0
	n.draw_colored_polygon(PackedVector2Array([tip, tip + l, tip + rr]), Color(col, 0.95 if is_local else 0.7))


func _draw_overlay() -> void:
	var col: Color = color
	var w := 58.0
	var y: float = -def.radius - 22.0
	var rect := Rect2(-w / 2.0, y, w, 9.0)
	overlay.draw_rect(rect.grow(2.0), GC.C_INK, true)
	overlay.draw_rect(Rect2(rect.position, Vector2(w * shown_hp / max_hp, 9.0)), Color(1, 1, 1, 0.85), true)
	var frac := hp / max_hp
	var hp_col := col if frac > 0.35 else GC.C_RED
	overlay.draw_rect(Rect2(rect.position, Vector2(w * frac, 9.0)), hp_col, true)
	overlay.draw_rect(Rect2(rect.position, Vector2(w * frac, 3.0)), Color(1, 1, 1, 0.35), true)
	for i in range(1, int(max_hp / 25.0) + 1):
		var x := rect.position.x + w * (i * 25.0) / max_hp
		if x < rect.end.x - 1.0:
			overlay.draw_line(Vector2(x, y), Vector2(x, y + 9.0), Color(GC.C_INK, 0.6), 1.0)
	if max_barrier > 0.0:
		var sy := y - 6.0
		var sr := Rect2(-w / 2.0, sy, w, 4.0)
		overlay.draw_rect(sr.grow(1.5), GC.C_INK, true)
		overlay.draw_rect(Rect2(sr.position, Vector2(w * barrier / max_barrier, 4.0)), Color("9ff3ff"), true)
		if barrier > 0.5:
			# Hex bubble: faint while up, bright for a moment when it soaks a hit
			var br: float = def.radius + 11.0
			var pts := PackedVector2Array()
			for i in 7:
				pts.append(Vector2.from_angle(TAU * i / 6.0 + _t * 0.4) * br)
			var a := 0.16 + 0.5 * shield_flash
			overlay.draw_polyline(pts, Color(0.62, 0.95, 1.0, a), 2.0 + 2.0 * shield_flash, true)
			if shield_flash > 0.0:
				overlay.draw_colored_polygon(pts.slice(0, 6), Color(0.62, 0.95, 1.0, 0.18 * shield_flash))
	_draw_buffs(rect)
	if shield > 0.0:
		var pulse := 0.5 + 0.5 * sin(_t * 14.0)
		overlay.draw_circle(Vector2.ZERO, def.radius + 14.0, Color(0.6, 0.95, 1.0, 0.10 + 0.06 * pulse))
		overlay.draw_arc(Vector2.ZERO, def.radius + 14.0, 0, TAU, 48, Color(0.7, 1.0, 1.0, 0.5 + 0.3 * pulse), 2.5, true)
	if stun > 0.0:
		for i in 3:
			var a := _t * 6.0 + i * TAU / 3.0
			var p: Vector2 = Vector2(cos(a) * 18.0, -def.radius - 30.0 + sin(a) * 6.0)
			overlay.draw_circle(p, 4.0, Color("ffe066"))
			overlay.draw_circle(p, 2.0, Color.WHITE)


## Little timer badges to the right of the health bar for active power-ups.
func _draw_buffs(bar: Rect2) -> void:
	var x := bar.end.x + 12.0
	var cy := bar.get_center().y - 2.0
	for b in [["power", buff_power], ["armor", buff_armor]]:
		if b[1] <= 0.0:
			continue
		var col: Color = GC.PICKUPS[b[0]].color
		overlay.draw_circle(Vector2(x, cy), 9.0, GC.C_INK)
		overlay.draw_arc(Vector2(x, cy), 8.0, -PI / 2.0, -PI / 2.0 + TAU * b[1] / GC.BUFF_TIME, 24, col, 2.5, true)
		PickupIcon.draw_icon(overlay, b[0], Vector2(x, cy), 5.0, col)
		x += 21.0
	if buff_power > 0.0:
		var g := 0.5 + 0.5 * sin(_t * 10.0)
		overlay.draw_arc(Vector2.ZERO, def.radius + 5.0, 0, TAU, 40, Color(GC.PICKUPS.power.color, 0.35 + 0.25 * g), 3.0, true)


## Bot art is drawn ~96 units wide on a 128-unit canvas, rasterized at 2x.
func art_scale() -> float:
	return (def.radius * 2.0 + 6.0) / 96.0 * 0.5


func hit_flash() -> void:
	flash_amt = 1.0


func kick(amount: float) -> void:
	head_kick = amount
