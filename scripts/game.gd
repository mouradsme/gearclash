extends Node2D
## The match. The server (host) runs the simulation and sends snapshots;
## clients send inputs, predict their own bot and play effects.

const AI := preload("res://scripts/ai.gd")
const FieldFx := preload("res://scripts/field_fx.gd")
const HUD := preload("res://scripts/hud.gd")
const Touch := preload("res://scripts/touch.gd")
const Controls := preload("res://scripts/controls.gd")
const Holes := preload("res://scripts/holes.gd")
const PickupNode := preload("res://scripts/pickup.gd")
const Planner := preload("res://scripts/planner.gd")
const PHASES := ["wait", "countdown", "play", "over", "plan", "resolve"]
const EMPTY_INPUT := {"move": Vector2.ZERO, "aim": 0.0, "attack": false, "sseq": 0, "seq": 0}

var bots := {} # peer id -> Bot
var bot_order: Array = [] # sorted ids; snapshots refer to bots by index (peer ids don't fit in float32)
var inputs := {}
var stats := {} # peer id -> {kills, deaths, dmg}
var respawn := {} # peer id -> seconds left
var projectiles := {} # pid -> Projectile
var fields: Array = [] # server-side field state
var next_pid := 1
var pickups := {} # pickup id -> {kind, pos, node}; nodes exist on every peer
var next_pickup_id := 1
var pickup_t := 3.0 # server: seconds until the next pickup appears
# Actions mode (turn-based)
var actions := false
var round_no := 0
var plans := {} # server: bot id -> {kind, target}
var locked := {} # server: bot ids that locked in this round
var ready_count := 0 # every peer: how many have locked in (for the HUD)
var resolve_t := 0.0
var jumps := {} # server: bot id -> {from, to, t}
var _queue: Array = [] # server: timed steps of the current resolve
var planner: Node2D
var phase := "wait" # wait, countdown, play, over
var time_left := GC.MATCH_TIME
var countdown := GC.COUNTDOWN
var frame := 0
var ready_peers := {}
var local_id := 1
var local_seq := 0
var my_bot: Bot
var over_reason := ""
var resigned := {} # peer id -> true for players who resigned this match

var floor_layer: Node2D
var fx_below: Node2D
var entities: Node2D
var proj_layer: Node2D
var fx_above: Node2D
var camera: Camera2D
var hud: CanvasLayer
var touch: CanvasLayer
var controls: Node2D
var mode := "ffa"
var brains := {} # AI id -> brain (server only)
var autopilot # testing aid: "--autopilot" lets the AI drive the local bot
var trauma := 0.0
var _shake_t := 0.0


func _ready() -> void:
	local_id = multiplayer.get_unique_id()
	Levels.current = Net.level
	actions = Net.style == "actions"
	_build_arena()
	camera = Camera2D.new()
	camera.position = GC.WORLD / 2.0
	add_child(camera)
	camera.make_current()

	mode = Net.mode
	var ids := Net.players.keys()
	ids.sort_custom(func(a, b): return Net.players[a].slot < Net.players[b].slot)
	var team_count := [0, 0]
	for id in ids:
		var info: Dictionary = Net.players[id]
		var b := Bot.new()
		b.game = self
		b.setup(id, info, id == local_id, mode)
		var t := int(info.get("team", 0)) % 2
		b.position = GC.start_spawn(info, mode, team_count[t])
		team_count[t] += 1
		b.shield = GC.SPAWN_SHIELD
		entities.add_child(b)
		bots[id] = b
		stats[id] = {"kills": 0, "deaths": 0, "dmg": 0}
		inputs[id] = EMPTY_INPUT.duplicate()
		inputs[id].aim = 0.0 if b.position.x < GC.WORLD.x / 2.0 else PI
		b.aim = inputs[id].aim
		if info.get("ai", false) and multiplayer.is_server():
			brains[id] = AI.new()
	my_bot = bots.get(local_id)
	bot_order = bots.keys()
	bot_order.sort()

	controls = Controls.new()
	add_child(controls)
	touch = Touch.new()
	add_child(touch)
	controls.touch = touch
	hud = HUD.new()
	hud.game = self
	add_child(hud)
	if actions:
		touch.set_enabled(false)
		planner = Planner.new()
		planner.game = self
		add_child(planner)

	for a in OS.get_cmdline_user_args():
		if a == "--autopilot":
			autopilot = AI.new()
		elif a.begins_with("--matchtime="):
			time_left = float(a.get_slice("=", 1))
		elif a.begins_with("--resign="): # testing aid: resign after N seconds
			get_tree().create_timer(float(a.get_slice("=", 1))).timeout.connect(request_resign)
		elif a.begins_with("--resignmenu="): # testing aid: open the resign dialog after N seconds
			get_tree().create_timer(float(a.get_slice("=", 1))).timeout.connect(func(): hud.open_resign_menu())
	if multiplayer.is_server():
		ready_peers[local_id] = true
		_check_all_ready()
	else:
		_announce_ready()
	Sfx.play("spawn")


## Clients keep telling the host they're loaded until the countdown starts
## (the host may still be switching scenes when the first message arrives).
func _announce_ready() -> void:
	while phase == "wait" and is_inside_tree() and Net.is_online():
		_client_ready.rpc_id(1)
		await get_tree().create_timer(0.5).timeout


# ------------------------------------------------------------------ arena
func _build_arena() -> void:
	floor_layer = Node2D.new()
	add_child(floor_layer)
	var floor_spr := Sprite2D.new()
	floor_spr.texture = GC.tex("res://assets/arena/floor.svg")
	floor_spr.centered = false
	floor_spr.scale = Vector2(0.5, 0.5)
	floor_spr.modulate = Levels.data().tint
	floor_layer.add_child(floor_spr)
	var holes := Holes.new()
	floor_layer.add_child(holes)
	# Faint pads where pickups appear
	for sp in Levels.pickup_spots():
		var pad := Node2D.new()
		pad.position = sp
		pad.draw.connect(func():
			pad.draw_circle(Vector2.ZERO, 26.0, Color(1, 1, 1, 0.035))
			pad.draw_arc(Vector2.ZERO, 26.0, 0, TAU, 40, Color(Levels.data().accent, 0.22), 2.0, true)
			for i in 4:
				var a := i * TAU / 4.0 + PI / 4.0
				pad.draw_line(Vector2.from_angle(a) * 30.0, Vector2.from_angle(a) * 38.0, Color(Levels.data().accent, 0.3), 2.0))
		floor_layer.add_child(pad)
	# Soft pulsing light pools on the spawn pads
	for i in 2:
		var glow := Sprite2D.new()
		glow.texture = Fx.t("soft")
		glow.material = Fx.add_mat()
		glow.position = GC.SPAWNS[i]
		glow.modulate = Color(GC.TEAM_COLORS[i], 0.18)
		glow.scale = Vector2.ONE * 3.6
		floor_layer.add_child(glow)
		var tw := glow.create_tween().set_loops()
		tw.tween_property(glow, "modulate:a", 0.32, 1.4).set_trans(Tween.TRANS_SINE)
		tw.tween_property(glow, "modulate:a", 0.14, 1.4).set_trans(Tween.TRANS_SINE)

	fx_below = Node2D.new()
	add_child(fx_below)
	entities = Node2D.new()
	entities.y_sort_enabled = true
	add_child(entities)
	proj_layer = Node2D.new()
	add_child(proj_layer)
	fx_above = Node2D.new()
	fx_above.z_index = 10
	add_child(fx_above)

	# Walls
	var walls := StaticBody2D.new()
	walls.collision_layer = 1
	var r := GC.ARENA
	for rect in [Rect2(-200, -200, GC.WORLD.x + 400, r.position.y + 200), Rect2(-200, r.end.y, GC.WORLD.x + 400, 400),
			Rect2(-200, -200, r.position.x + 200, GC.WORLD.y + 400), Rect2(r.end.x, -200, 400, GC.WORLD.y + 400)]:
		var cs := CollisionShape2D.new()
		var sh := RectangleShape2D.new()
		sh.size = rect.size
		cs.shape = sh
		cs.position = rect.get_center()
		walls.add_child(cs)
	add_child(walls)
	# Obstacles
	for p in Levels.blocks():
		var body := StaticBody2D.new()
		body.position = p
		var cs := CollisionShape2D.new()
		var sh := RectangleShape2D.new()
		sh.size = Vector2.ONE * GC.BLOCK_HALF * 2.0
		cs.shape = sh
		body.add_child(cs)
		var s := Sprite2D.new()
		s.texture = GC.tex("res://assets/arena/block.svg")
		s.scale = Vector2.ONE * 0.5
		s.position = Vector2(0, 0)
		body.add_child(s)
		entities.add_child(body)
	for p in Levels.pillars():
		var body := StaticBody2D.new()
		body.position = p
		var cs := CollisionShape2D.new()
		var sh := CircleShape2D.new()
		sh.radius = GC.PILLAR_R
		cs.shape = sh
		body.add_child(cs)
		var s := Sprite2D.new()
		s.texture = GC.tex("res://assets/arena/pillar.svg")
		s.scale = Vector2.ONE * 0.5
		body.add_child(s)
		var glow := Sprite2D.new()
		glow.texture = Fx.t("soft")
		glow.material = Fx.add_mat()
		glow.modulate = Color(GC.C_CYAN, 0.35)
		glow.scale = Vector2.ONE * 1.4
		body.add_child(glow)
		var tw := glow.create_tween().set_loops()
		tw.tween_property(glow, "modulate:a", 0.6, 0.9).set_trans(Tween.TRANS_SINE)
		tw.tween_property(glow, "modulate:a", 0.25, 0.9).set_trans(Tween.TRANS_SINE)
		entities.add_child(body)
	# Floating dust motes
	var motes := CPUParticles2D.new()
	motes.position = GC.WORLD / 2.0
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = GC.ARENA.size / 2.0
	motes.amount = 40
	motes.lifetime = 6.0
	motes.preprocess = 6.0
	motes.texture = Fx.t("dot")
	motes.material = Fx.add_mat()
	motes.gravity = Vector2(0, -6)
	motes.initial_velocity_min = 2
	motes.initial_velocity_max = 12
	motes.spread = 180
	motes.scale_amount_min = 0.1
	motes.scale_amount_max = 0.22
	motes.color_ramp = Fx._ramp([Color(0.6, 0.7, 1.0, 0.0), Color(0.6, 0.7, 1.0, 0.35), Color(0.6, 0.7, 1.0, 0.0)])
	motes.z_index = 5
	add_child(motes)


# ------------------------------------------------------------------ main loop
func _process(delta: float) -> void:
	# Screen shake
	trauma = maxf(0.0, trauma - delta * 1.6)
	_shake_t += delta
	var s := trauma * trauma
	camera.offset = Vector2(sin(_shake_t * 61.0), cos(_shake_t * 47.0)) * 14.0 * s
	camera.rotation = sin(_shake_t * 33.0) * 0.012 * s
	if my_bot:
		var cd: float = my_bot.def.special.cd
		touch.cd_ratio = clampf(my_bot.cd_special / cd, 0.0, 1.0)
		touch.cd_left = my_bot.cd_special
		touch.skill_name = my_bot.def.special.name
		touch.accent = my_bot.def.color


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_server_tick(delta)
	else:
		_client_tick(delta)


func _server_tick(delta: float) -> void:
	if actions:
		_actions_tick(delta)
		return
	match phase:
		"countdown":
			countdown -= delta
			if countdown <= 0.0:
				phase = "play"
		"play":
			time_left -= delta
			if time_left <= 0.0:
				time_left = 0.0
				_end_match("")
	var playing := phase == "play"
	if my_bot:
		var inp: Dictionary = _local_input(delta, playing and my_bot.alive and not hud.menu_open)
		inputs[local_id] = inp
	for id in brains:
		var me: Bot = bots.get(id)
		if me == null:
			continue
		var inp: Dictionary = brains[id].think(delta, me, _enemies_of(me), pickups)
		if not playing:
			inp.move = Vector2.ZERO
			inp.attack = false
		inputs[id] = inp

	_update_fields(delta, playing)
	if playing:
		_update_pickups(delta)
	for id in bots:
		var b: Bot = bots[id]
		b.tick_timers(delta)
		if not b.alive:
			continue
		var inp: Dictionary = inputs.get(id, EMPTY_INPUT)
		b.aim = inp.aim
		b.step_move(delta, inp.move if playing else Vector2.ZERO)
		if playing and b.dash_time <= 0.0 and Levels.in_hole(b.position, b.def.radius * 0.45):
			_fall(b)
			continue
		if b.dash_time > 0.0:
			_dash_damage(b)
		if not playing:
			b.last_special_seq = inp.sseq
			continue
		var can_act := b.stun <= 0.0 and b.dash_time <= 0.0
		if inp.attack and can_act and b.cd_attack <= 0.0:
			_do_attack(b)
		if inp.sseq != b.last_special_seq:
			b.last_special_seq = inp.sseq
			if can_act and b.cd_special <= 0.0:
				_do_special(b, inp.move)

	for id in respawn.keys():
		respawn[id] -= delta
		if respawn[id] <= 0.0:
			respawn.erase(id)
			_respawn(id)

	frame += 1
	if frame % GC.SNAP_EVERY == 0 and not Net.practice:
		_send_snapshot()


func _client_tick(delta: float) -> void:
	if actions:
		if phase == "countdown":
			countdown = maxf(0.0, countdown - delta)
		elif phase == "plan":
			time_left = maxf(0.0, time_left - delta)
		return
	if phase == "countdown":
		countdown = maxf(0.0, countdown - delta)
	elif phase == "play":
		time_left = maxf(0.0, time_left - delta)
	if my_bot == null or phase == "wait":
		return
	var playing := phase == "play" and my_bot.alive
	var inp: Dictionary = _local_input(delta, playing and not hud.menu_open)
	local_seq += 1
	_server_input.rpc_id(1, local_seq, inp.move, inp.aim, inp.attack, inp.sseq)
	my_bot.aim = inp.aim
	if not my_bot.alive:
		return
	# Predict our own dash so it feels instant
	if inp.sseq != my_bot.last_special_seq:
		my_bot.last_special_seq = inp.sseq
		if playing and my_bot.bot_id == "zip" and my_bot.cd_special <= 0.05 and my_bot.stun <= 0.0 and my_bot.dash_time <= 0.0:
			my_bot.start_dash(inp.move if inp.move.length() > 0.1 else Vector2.from_angle(inp.aim))
			my_bot.cd_special = my_bot.def.special.cd
	my_bot.step_move(delta, inp.move)
	my_bot.history[local_seq] = my_bot.position
	if my_bot.history.size() > 180:
		my_bot.history.erase(my_bot.history.keys().min())


func _local_input(delta: float, allow: bool) -> Dictionary:
	if autopilot:
		var inp: Dictionary = autopilot.think(delta, my_bot, _enemies_of(my_bot))
		if not allow:
			inp.move = Vector2.ZERO
			inp.attack = false
		return inp
	return controls.sample(my_bot, allow)


# ------------------------------------------------------------------ abilities (server)
func _do_attack(b: Bot) -> void:
	var a: Dictionary = b.def.attack
	b.cd_attack = a.cd
	var fwd := Vector2.from_angle(b.aim)
	match b.bot_id:
		"rivet":
			for o in _enemies_of(b):
				var d: Vector2 = o.position - b.position
				if d.length() < a.range + o.def.radius and absf(angle_difference(d.angle(), b.aim)) < a.arc / 2.0:
					_damage(o, a.dmg, b.peer_id, d.normalized() * a.knock, 0.0)
		"zip":
			b.barrel = -b.barrel
			var origin := b.position + fwd * 30.0 + fwd.orthogonal() * 9.0 * b.barrel
			_spawn_projectile("bolt", b, origin, fwd)
		"volta":
			_spawn_projectile("orb", b, b.position + fwd * 34.0, fwd)
	_fx_attack.rpc(b.peer_id, b.aim, b.barrel)


func _do_special(b: Bot, mv: Vector2, at: Vector2 = Vector2.INF) -> void:
	var sp: Dictionary = b.def.special
	b.cd_special = sp.cd
	match b.bot_id:
		"rivet":
			for o in _enemies_of(b):
				var d: Vector2 = o.position - b.position
				if d.length() < sp.radius + o.def.radius:
					var falloff: float = 1.0 - clampf(d.length() / (sp.radius + o.def.radius), 0.0, 1.0) * 0.4
					_damage(o, int(sp.dmg * falloff), b.peer_id, d.normalized() * sp.knock, sp.stun)
			_fx_special.rpc(b.peer_id, b.position, b.aim)
		"zip":
			var dir := mv if mv.length() > 0.1 else Vector2.from_angle(b.aim)
			b.start_dash(dir)
			_fx_special.rpc(b.peer_id, b.position, dir.angle())
		"volta":
			var dir := Vector2.from_angle(b.aim)
			var dist: float = sp.range
			if at != Vector2.INF:
				dist = minf(sp.range, b.position.distance_to(at))
			var target: Vector2 = b.position + dir * dist
			while dist > 0.0 and GC.solid_at(target, 10.0):
				dist -= 10.0
				target = b.position + dir * dist
			fields.append({"pos": target, "owner": b.peer_id, "life": sp.life, "tick": 0.0})
			_fx_special.rpc(b.peer_id, target, b.aim)


func _dash_damage(b: Bot) -> void:
	for o in _enemies_of(b):
		if o in b.dash_hit:
			continue
		if o.position.distance_to(b.position) < b.def.radius + o.def.radius + 8.0:
			b.dash_hit.append(o)
			_damage(o, b.def.special.dmg, b.peer_id, b.dash_dir * 250.0, 0.0)


func _update_fields(delta: float, playing: bool) -> void:
	for id in bots:
		bots[id].slow = 0.0
	var sp: Dictionary = GC.bot("volta").special
	for f in fields.duplicate():
		f.life -= delta
		f.tick -= delta
		var hit_now: bool = f.tick <= 0.0
		if hit_now:
			f.tick += sp.tick
		var owner_bot: Bot = bots.get(f.owner)
		for id in bots:
			var o: Bot = bots[id]
			if not o.alive or not _hostile(owner_bot, f.owner, o):
				continue
			if o.position.distance_to(f.pos) < sp.radius + o.def.radius * 0.5:
				o.slow = sp.slow
				if hit_now and playing:
					_damage(o, sp.dmg, f.owner, Vector2.ZERO, 0.0, true)
		if f.life <= 0.0:
			fields.erase(f)


func _enemies_of(b: Bot) -> Array:
	var out := []
	for id in bots:
		var o: Bot = bots[id]
		if o.alive and not o.gone and _hostile(b, b.peer_id, o):
			out.append(o)
	return out


## Can the owner (bot, or its id if the bot is gone) damage o? No friendly fire in team mode.
func _hostile(owner_bot: Bot, owner_id: int, o: Bot) -> bool:
	if o.peer_id == owner_id or o.gone:
		return false
	if mode == "teams" and owner_bot != null and owner_bot.team == o.team:
		return false
	return true


func _damage(target: Bot, amount: int, attacker: int, knock: Vector2, stun: float, quiet: bool = false) -> void:
	if not (phase == "play" or phase == "resolve") or target.is_invulnerable() or amount <= 0:
		return
	var src: Bot = bots.get(attacker)
	if actions:
		amount = int(round(amount * 1.6)) # fewer, bigger hits in the turn-based mode
	if src and src.buff_power > 0.0:
		amount = int(round(amount * 1.5))
	if target.buff_armor > 0.0:
		amount = maxi(1, int(round(amount * 0.5)))
	if target.guard:
		amount = maxi(1, int(round(amount * 0.4)))
		knock *= 0.15
		stun = 0.0
	# Shield soaks damage first and stops recharging for a moment
	var absorbed := 0
	if target.max_barrier > 0.0:
		absorbed = mini(amount, int(floor(target.barrier)))
		target.barrier -= absorbed
		target.barrier_delay = GC.SHIELD_DELAY
	target.hp -= amount - absorbed
	target.knock += knock
	target.stun = maxf(target.stun, stun)
	if attacker != target.peer_id and bots.has(attacker):
		target.last_hitter = attacker
		target.last_hit_t = 4.0
	if stats.has(attacker):
		stats[attacker].dmg += amount
	_fx_hit.rpc(target.peer_id, amount, attacker, knock.normalized() if knock.length() > 0 else Vector2.ZERO, quiet, absorbed)
	if target.hp <= 0.0:
		_kill(target, attacker)


## Server: a bot went over the edge of a hole. Whoever hit it last gets the KO.
func _fall(b: Bot) -> void:
	var by := b.peer_id
	if b.last_hit_t > 0.0 and bots.has(b.last_hitter):
		by = b.last_hitter
	_kill(b, by, true)


func _kill(target: Bot, attacker: int, fell: bool = false) -> void:
	var pos := target.position
	target.hp = 0.0
	target.set_alive(false)
	stats[target.peer_id].deaths += 1
	if attacker != target.peer_id and stats.has(attacker):
		stats[attacker].kills += 1
	respawn[target.peer_id] = GC.RESPAWN_TIME
	_fx_death.rpc(target.peer_id, pos, attacker, stats, fell)


func _respawn(id: int) -> void:
	var b: Bot = bots.get(id)
	if b == null or b.gone:
		return
	var choices: Array = GC.SPAWNS
	if mode == "teams":
		choices = GC.SPAWNS_LEFT if b.team == 0 else GC.SPAWNS_RIGHT
	var best: Vector2 = choices[0]
	var best_d := -1.0
	for sp in choices:
		var nearest := INF
		for o in _enemies_of(b):
			nearest = minf(nearest, sp.distance_to(o.position))
		for oid in bots:
			if oid != id and bots[oid].alive and sp.distance_to(bots[oid].position) < 60.0:
				nearest = minf(nearest, 0.0) # occupied
		if nearest > best_d:
			best_d = nearest
			best = sp
	b.position = best
	b.set_alive(true)
	b.shield = GC.SPAWN_SHIELD
	_fx_respawn.rpc(id, best)


# ------------------------------------------------------------------ projectiles
func _spawn_projectile(kind: String, b: Bot, pos: Vector2, dir: Vector2) -> void:
	var pid := next_pid
	next_pid += 1
	_fx_projectile.rpc(pid, kind, b.peer_id, pos, dir)


func server_projectile_step(p: Projectile) -> void:
	var hit_id := 0
	var owner_bot: Bot = bots.get(p.owner_id)
	for id in bots:
		var o: Bot = bots[id]
		if not o.alive or o.dash_time > 0.0 or not _hostile(owner_bot, p.owner_id, o):
			continue
		if o.position.distance_to(p.position) < o.def.radius + p.radius:
			hit_id = id
			break
	if hit_id != 0 or GC.solid_at(p.position, 3.0) or p.life <= 0.0:
		_end_projectile(p, hit_id)


func _end_projectile(p: Projectile, hit_id: int) -> void:
	p.dead = true
	if p.kind == "bolt":
		if hit_id != 0:
			_damage(bots[hit_id], GC.bot("zip").attack.dmg, p.owner_id, p.vel.normalized() * 60.0, 0.0)
	else:
		var a: Dictionary = GC.bot("volta").attack
		var owner_bot: Bot = bots.get(p.owner_id)
		for id in bots:
			var o: Bot = bots[id]
			if o.alive and _hostile(owner_bot, p.owner_id, o) and o.position.distance_to(p.position) < a.splash + o.def.radius:
				_damage(o, a.dmg, p.owner_id, (o.position - p.position).normalized() * 220.0, 0.0)
	_fx_projectile_end.rpc(p.pid, p.position, hit_id)


# ------------------------------------------------------------------ actions mode
## Server tick for the turn-based mode: plan -> resolve -> plan ... for N rounds.
func _actions_tick(delta: float) -> void:
	match phase:
		"countdown":
			countdown -= delta
			if countdown <= 0.0:
				_start_plan()
		"plan":
			time_left -= delta
			if time_left <= 0.0 or _all_locked():
				_start_resolve()
		"resolve":
			resolve_t += delta
			while not _queue.is_empty() and _queue[0].t <= resolve_t:
				_run_step(_queue.pop_front())
			if resolve_t >= GC.RESOLVE_TIME:
				if round_no >= Net.rounds:
					_end_match("")
				else:
					_start_plan()
	var live := phase == "resolve"
	_update_fields(delta, live)
	if live:
		_collect_pickups()
	for id in bots:
		var b: Bot = bots[id]
		if live:
			b.tick_timers(delta)
		if not b.alive:
			continue
		if jumps.has(id):
			_jump_step(id, b, delta)
			continue
		b.step_move(delta, Vector2.ZERO)
		if live and b.dash_time <= 0.0 and Levels.in_hole(b.position, b.def.radius * 0.45):
			_fall(b)
			continue
		if b.dash_time > 0.0:
			_dash_damage(b)
	frame += 1
	if frame % GC.SNAP_EVERY == 0 and not Net.practice:
		_send_snapshot()


func _all_locked() -> bool:
	for id in bots:
		var b: Bot = bots[id]
		if b.alive and not b.gone and not locked.has(id):
			return false
	return true


func _start_plan() -> void:
	for id in respawn.keys():
		_respawn(id)
	respawn.clear()
	round_no += 1
	plans.clear()
	locked.clear()
	jumps.clear()
	_queue.clear()
	if round_no % 2 == 1:
		_spawn_pickup()
	_sync_round.rpc(round_no, "plan", float(Net.plan_time))
	for id in brains:
		var b: Bot = bots.get(id)
		if b and b.alive and not b.gone:
			_set_plan(id, brains[id].plan(b, self), true)


@rpc("authority", "call_local", "reliable")
func _sync_round(r: int, ph: String, t: float) -> void:
	round_no = r
	phase = ph
	time_left = t
	ready_count = 0
	for id in bots:
		var b: Bot = bots[id]
		b.guard = false
		b.skill_rounds = maxi(0, b.skill_rounds - 1)
	if planner:
		planner.on_plan_start()
	hud.on_round_start()
	if autopilot and my_bot and my_bot.alive and not my_bot.gone:
		var p: Dictionary = autopilot.plan(my_bot, self)
		submit_plan(p.kind, p.target, true)


## Player (or host) sends their plan; lock = they're done choosing.
func submit_plan(kind: String, target: Vector2, lock: bool) -> void:
	if multiplayer.is_server():
		_set_plan(local_id, {"kind": kind, "target": target}, lock)
	else:
		_rpc_plan.rpc_id(1, kind, target, lock)


@rpc("any_peer", "reliable")
func _rpc_plan(kind: String, target: Vector2, lock: bool) -> void:
	if multiplayer.is_server():
		_set_plan(multiplayer.get_remote_sender_id(), {"kind": kind, "target": target}, lock)


func _set_plan(id: int, p: Dictionary, lock: bool) -> void:
	var b: Bot = bots.get(id)
	if phase != "plan" or b == null or not b.alive or b.gone:
		return
	plans[id] = sanitize_plan(b, p.kind, p.target)
	if lock:
		locked[id] = true
	else:
		locked.erase(id)
	_sync_ready.rpc(locked.size())


@rpc("authority", "call_local", "reliable")
func _sync_ready(n: int) -> void:
	ready_count = n


## Keep a plan legal: jumps inside the bot's range and onto open floor,
## the skill only when it's recharged. Used by the server and for previews.
static func sanitize_plan(b: Bot, kind: String, target: Vector2) -> Dictionary:
	if target == Vector2.INF:
		target = b.position + Vector2.from_angle(b.aim) * 120.0
	match kind:
		"jump":
			var r: float = b.def.jump
			if target.distance_to(b.position) > r:
				target = b.position + (target - b.position).normalized() * r
			var rad: float = b.def.radius
			target.x = clampf(target.x, GC.ARENA.position.x + rad, GC.ARENA.end.x - rad)
			target.y = clampf(target.y, GC.ARENA.position.y + rad, GC.ARENA.end.y - rad)
			var steps := 0
			while GC.solid_at(target, rad) and steps < 80:
				target = target.move_toward(b.position, 6.0)
				steps += 1
		"attack", "guard":
			pass
		"skill":
			if b.skill_rounds > 0:
				kind = "guard"
		_:
			kind = "wait"
	if (kind == "attack" or kind == "skill") and target.distance_to(b.position) < 1.0:
		target = b.position + Vector2.from_angle(b.aim) * 100.0
	return {"kind": kind, "target": target}


func _start_resolve() -> void:
	resolve_t = 0.0
	_queue.clear()
	for id in plans:
		var b: Bot = bots.get(id)
		if b == null or not b.alive or b.gone:
			continue
		var p: Dictionary = plans[id]
		match p.kind:
			"jump":
				jumps[id] = {"from": b.position, "to": p.target, "t": 0.0}
				b.set_air(true)
			"attack":
				var times := [0.6, 0.75] # rivet: lunge, then punch
				match b.bot_id:
					"zip":
						times = [0.6, 0.72, 0.84]
					"volta":
						times = [0.6, 0.95]
				for i in times.size():
					_queue.append({"t": times[i], "id": id, "what": "lunge" if b.bot_id == "rivet" and i == 0 else "attack", "at": p.target})
			"skill":
				_queue.append({"t": 0.65, "id": id, "what": "skill", "at": p.target})
	_queue.sort_custom(func(a, c): return a.t < c.t)
	_begin_resolve.rpc(plans)


@rpc("authority", "call_local", "reliable")
func _begin_resolve(all: Dictionary) -> void:
	phase = "resolve"
	time_left = 0.0
	for id in all:
		var b: Bot = bots.get(id)
		if b == null or not b.alive:
			continue
		match all[id].kind:
			"jump":
				b.hop()
				Fx.ring(fx_below, b.position, Color(b.color, 0.7), 10.0, 40.0, 0.3)
			"guard":
				b.guard = true
				b.shield_flash = 1.0
			"skill":
				b.skill_rounds = 2
	if planner:
		planner.on_resolve()
	hud.on_resolve_start()
	Sfx.play("go", 0.0, -6.0)


func _run_step(s: Dictionary) -> void:
	var b: Bot = bots.get(s.id)
	if b == null or not b.alive or b.gone or b.airborne:
		return
	var d: Vector2 = s.at - b.position
	if d.length() > 1.0:
		b.aim = d.angle()
	match s.what:
		"lunge":
			b.knock += d.normalized() * 640.0
		"attack":
			_do_attack(b)
		"skill":
			b.cd_special = 0.0
			if b.bot_id == "zip":
				_do_special(b, d.normalized())
			else:
				_do_special(b, Vector2.ZERO, s.at)


func _jump_step(id: int, b: Bot, delta: float) -> void:
	var j: Dictionary = jumps[id]
	j.t += delta
	var k := clampf(j.t / GC.JUMP_TIME, 0.0, 1.0)
	b.position = (j.from as Vector2).lerp(j.to, k * k * (3.0 - 2.0 * k))
	b.velocity = Vector2.ZERO
	if k >= 1.0:
		jumps.erase(id)
		b.set_air(false)
		if Levels.in_hole(b.position, b.def.radius * 0.45):
			_fall(b)


## Landing puff (every peer, when the visual hop ends).
func land_fx(b: Bot) -> void:
	if not b.alive:
		return
	Fx.ring(fx_below, b.position, Color(b.color, 0.8), 12.0, 56.0, 0.3)
	Fx.burst(fx_above, b.position, Color(0.75, 0.75, 0.85), 10, 220.0, 0.4, 0.6, "soft", 180.0)
	Sfx.play("punch", 0.1, -8.0)
	if b.is_local:
		_shake(0.18)


# ------------------------------------------------------------------ pickups (server)
func _update_pickups(delta: float) -> void:
	pickup_t -= delta
	if pickup_t <= 0.0:
		pickup_t = GC.PICKUP_EVERY
		_spawn_pickup()
	_collect_pickups()


func _collect_pickups() -> void:
	for pk in pickups.keys():
		var pu: Dictionary = pickups[pk]
		for id in bots:
			var b: Bot = bots[id]
			if b.alive and not b.gone and not b.airborne and b.position.distance_to(pu.pos) < b.def.radius + 22.0:
				_apply_pickup(b, pu.kind)
				_fx_pickup_take.rpc(pk, id)
				break


func _spawn_pickup() -> void:
	if pickups.size() >= GC.PICKUP_MAX:
		return
	var free := []
	for sp in Levels.pickup_spots():
		var taken := false
		for pk in pickups:
			if pickups[pk].pos.distance_to(sp) < 10.0:
				taken = true
		if not taken:
			free.append(sp)
	if free.is_empty():
		return
	var total := 0
	for k in GC.PICKUPS:
		total += GC.PICKUPS[k].weight
	var roll := randi() % total
	var kind := "heal"
	for k in GC.PICKUPS:
		roll -= GC.PICKUPS[k].weight
		if roll < 0:
			kind = k
			break
	_fx_pickup_spawn.rpc(next_pickup_id, kind, free[randi() % free.size()])
	next_pickup_id += 1


func _apply_pickup(b: Bot, kind: String) -> void:
	match kind:
		"heal":
			b.hp = minf(b.max_hp, b.hp + GC.HEAL_AMOUNT)
		"reset":
			b.cd_attack = 0.0
			b.cd_special = 0.0
		"power":
			b.buff_power = GC.BUFF_TIME
		"armor":
			b.buff_armor = GC.BUFF_TIME
			b.barrier = b.max_barrier


@rpc("authority", "call_local", "reliable")
func _fx_pickup_spawn(pk: int, kind: String, pos: Vector2) -> void:
	var n := PickupNode.new()
	n.setup(pk, kind, pos)
	entities.add_child(n)
	pickups[pk] = {"kind": kind, "pos": pos, "node": n}
	Fx.ring(fx_below, pos, GC.PICKUPS[kind].color, 10.0, 46.0, 0.4)


@rpc("authority", "call_local", "reliable")
func _fx_pickup_take(pk: int, id: int) -> void:
	var pu: Dictionary = pickups.get(pk, {})
	pickups.erase(pk)
	if pu.is_empty():
		return
	var kind: String = pu.kind
	var col: Color = GC.PICKUPS[kind].color
	if is_instance_valid(pu.node):
		pu.node.queue_free()
	var b: Bot = bots.get(id)
	Fx.ring(fx_above, pu.pos, col, 16.0, 70.0, 0.35)
	Fx.burst(fx_above, pu.pos, col, 16, 300.0, 0.5, 0.5, "spark", 180.0)
	Sfx.play("pickup", 0.04)
	if b == null:
		return
	# Clients mirror the timed effects for display; the server already applied them
	if not multiplayer.is_server():
		match kind:
			"power":
				b.buff_power = GC.BUFF_TIME
			"armor":
				b.buff_armor = GC.BUFF_TIME
			"reset":
				b.cd_attack = 0.0
				b.cd_special = 0.0
	b.hit_flash()
	Fx.floating_text(fx_above, b.position, GC.PICKUPS[kind].text, col, 22 if b.is_local else 18)
	if b.is_local:
		_shake(0.12)


# ------------------------------------------------------------------ match flow
func _check_all_ready() -> void:
	if phase != "wait":
		return
	for id in Net.players:
		if not Net.players[id].get("ai", false) and not ready_peers.has(id):
			return
	phase = "countdown"
	countdown = GC.COUNTDOWN
	_sync_phase.rpc(phase, time_left, countdown)


func _end_match(reason: String) -> void:
	if phase == "over":
		return
	phase = "over"
	over_reason = reason
	if not Net.practice:
		_send_snapshot()
	_match_over.rpc(stats, reason)


## Server: a player disconnected mid-match. Their bot leaves; the match ends
## if fewer than two sides remain.
func on_player_left(id: int) -> void:
	if not multiplayer.is_server() or phase == "over":
		return
	_fx_player_left.rpc(id)
	_check_sides("Everyone else left the match.")


## Server: end the match once fewer than two sides still have a bot in the arena.
func _check_sides(reason: String) -> void:
	var sides := {}
	for bid in bots:
		var b: Bot = bots[bid]
		if not b.gone:
			sides[b.team if mode == "teams" else bid] = true
	if sides.size() < 2:
		_end_match(reason)


## Can the local player resign right now?
func can_resign() -> bool:
	return my_bot != null and not my_bot.gone and phase in ["countdown", "play", "plan", "resolve"]


## Local player gives up. Their bot leaves the arena; if only one side is
## left, that side wins straight away.
func request_resign() -> void:
	if not can_resign():
		return
	if multiplayer.is_server():
		_do_resign(local_id)
	else:
		_rpc_resign.rpc_id(1)


@rpc("any_peer", "reliable")
func _rpc_resign() -> void:
	if multiplayer.is_server():
		_do_resign(multiplayer.get_remote_sender_id())


func _do_resign(id: int) -> void:
	var b: Bot = bots.get(id)
	if b == null or b.gone or phase == "over" or phase == "wait":
		return
	_fx_resigned.rpc(id)
	_check_sides("%s resigned." % b.pname)


@rpc("authority", "call_local", "reliable")
func _fx_resigned(id: int) -> void:
	var b: Bot = bots.get(id)
	if b == null:
		return
	if b.alive:
		Fx.explosion(fx_above, b.position, b.def.color, false)
	b.gone = true
	b.set_alive(false)
	respawn.erase(id)
	resigned[id] = true
	hud.notice("%s resigned" % b.pname)
	if id == local_id:
		hud.on_local_resigned()


@rpc("authority", "call_local", "reliable")
func _fx_player_left(id: int) -> void:
	var b: Bot = bots.get(id)
	if b == null:
		return
	if b.alive:
		Fx.explosion(fx_above, b.position, b.def.color, false)
	b.gone = true
	b.set_alive(false)
	respawn.erase(id)
	hud.notice("%s disconnected" % b.pname)


func on_opponent_left() -> void:
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer or not multiplayer.is_server():
		# We are a client and the host is gone
		if phase != "over":
			phase = "over"
			hud.show_results(stats, "The host left the match.", false)
		return
	_end_match("Your opponent left the match.")


# ------------------------------------------------------------------ networking
## Compact snapshot: 11 floats per bot, well under one network packet for 8 bots.
func _send_snapshot() -> void:
	var data := PackedFloat32Array()
	for idx in bot_order.size():
		var id: int = bot_order[idx]
		var b: Bot = bots[id]
		data.append_array([idx, b.position.x, b.position.y, b.aim, b.hp, b.flags(), b.cd_special,
			b.velocity.x, b.velocity.y, inputs.get(id, EMPTY_INPUT).get("seq", 0), b.barrier])
	_snapshot.rpc(PHASES.find(phase), time_left, countdown, data)


@rpc("any_peer", "reliable")
func _client_ready() -> void:
	if multiplayer.is_server():
		ready_peers[multiplayer.get_remote_sender_id()] = true
		_check_all_ready()


@rpc("any_peer", "unreliable_ordered")
func _server_input(seq: int, mv: Vector2, a: float, attack: bool, sseq: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not bots.has(id):
		return
	inputs[id] = {"move": mv.limit_length(1.0), "aim": a, "attack": attack, "sseq": sseq, "seq": seq}


@rpc("authority", "unreliable_ordered")
func _snapshot(ph: int, t: float, cd: float, data: PackedFloat32Array) -> void:
	if phase != "over" and not actions:
		phase = PHASES[clampi(ph, 0, PHASES.size() - 1)]
	time_left = t
	countdown = cd
	for i in range(0, data.size() - 10, 11):
		var idx := int(data[i])
		var b: Bot = bots.get(bot_order[idx]) if idx < bot_order.size() else null
		if b:
			b.apply_snapshot(Vector2(data[i + 1], data[i + 2]), data[i + 3], data[i + 4], int(data[i + 5]),
				data[i + 6], Vector2(data[i + 7], data[i + 8]), int(data[i + 9]), data[i + 10])


@rpc("authority", "call_local", "reliable")
func _sync_phase(ph: String, t: float, cd: float) -> void:
	phase = ph
	time_left = t
	countdown = cd


@rpc("authority", "call_local", "reliable")
func _match_over(st: Dictionary, reason: String) -> void:
	phase = "over"
	stats = st
	touch.set_enabled(false)
	Sfx.play("fanfare", 0.0)
	hud.show_results(st, reason, true)


# ------------------------------------------------------------------ effects (all peers)
func _shake(amount: float) -> void:
	trauma = clampf(maxf(trauma, amount), 0.0, 1.0)


@rpc("authority", "call_local", "unreliable")
func _fx_attack(id: int, a: float, barrel: int) -> void:
	var b: Bot = bots.get(id)
	if b == null:
		return
	if not b.is_local or multiplayer.is_server():
		b.aim = a
	var fwd := Vector2.from_angle(a)
	match b.bot_id:
		"rivet":
			b.kick(12.0)
			var s := Sprite2D.new()
			s.texture = Fx.t("slash")
			s.material = Fx.add_mat()
			s.modulate = Color("ffd27a")
			s.position = b.position + fwd * 26.0
			s.rotation = a
			s.scale = Vector2(0.45, 0.7)
			fx_above.add_child(s)
			var tw := s.create_tween().set_parallel(true)
			tw.tween_property(s, "scale", Vector2(0.75, 1.0), 0.16).set_ease(Tween.EASE_OUT)
			tw.tween_property(s, "position", s.position + fwd * 14.0, 0.16)
			tw.tween_property(s, "modulate:a", 0.0, 0.2).set_delay(0.05)
			tw.chain().tween_callback(s.queue_free)
			Sfx.play("punch", 0.1, -4.0)
			if b.is_local:
				_shake(0.18)
		"zip":
			b.kick(4.0)
			var mz := b.position + fwd * 34.0 + fwd.orthogonal() * 9.0 * barrel
			Fx.flash(fx_above, mz, Color(b.def.color, 0.8), 26.0, 0.08)
			Sfx.play("zap", 0.12)
		"volta":
			b.kick(7.0)
			Fx.flash(fx_above, b.position + fwd * 40.0, Color(b.def.color, 0.9), 40.0, 0.12)
			Sfx.play("orb", 0.08)


@rpc("authority", "call_local", "reliable")
func _fx_special(id: int, pos: Vector2, a: float) -> void:
	var b: Bot = bots.get(id)
	if b == null:
		return
	b.cd_special = b.def.special.cd
	match b.bot_id:
		"rivet":
			b.kick(-8.0)
			Fx.ring(fx_below, pos, Color("ff8a3d"), 20.0, b.def.special.radius + 20.0, 0.35)
			Fx.ring(fx_below, pos, Color("ffe066"), 10.0, b.def.special.radius * 0.7, 0.45, 0.7)
			Fx.flash(fx_below, pos, Color(1.0, 0.6, 0.3, 0.7), 120.0, 0.25)
			Fx.burst(fx_above, pos, Color(0.55, 0.5, 0.6), 26, 420.0, 0.7, 1.2, "soft", 180.0, Vector2.RIGHT, false, 600.0)
			Fx.burst(fx_above, pos, Color("ffb547"), 20, 600.0, 0.4, 0.5, "spark", 180.0)
			Sfx.play("slam", 0.05)
			_shake(0.6)
		"zip":
			var dir := Vector2.from_angle(a)
			var dist: float = b.def.special.dist
			for i in 5:
				var ghost := Sprite2D.new()
				ghost.texture = b.base_spr.texture
				ghost.scale = b.base_spr.scale
				ghost.rotation = a
				ghost.position = pos + dir * dist * (i / 5.0)
				ghost.modulate = Color(b.def.color.lightened(0.4), 0.55 - i * 0.06)
				ghost.material = Fx.add_mat()
				fx_below.add_child(ghost)
				var tw := ghost.create_tween()
				tw.tween_interval(i * 0.03)
				tw.tween_property(ghost, "modulate:a", 0.0, 0.35)
				tw.tween_callback(ghost.queue_free)
			Fx.burst(fx_above, pos, Color("7cf6ff"), 14, 300.0, 0.35, 0.5, "spark", 40.0, -dir)
			Sfx.play("dash", 0.08)
		"volta":
			var f := FieldFx.new()
			f.position = pos
			f.radius = b.def.special.radius
			f.life = b.def.special.life
			f.color = b.def.color
			fx_below.add_child(f)
			Fx.flash(fx_above, pos, Color(b.def.color, 0.8), 90.0, 0.2)
			b.kick(6.0)
			Sfx.play("field", 0.05)


@rpc("authority", "call_local", "reliable")
func _fx_hit(id: int, amount: int, attacker: int, dir: Vector2, quiet: bool, absorbed: int = 0) -> void:
	var b: Bot = bots.get(id)
	if b == null:
		return
	b.hit_flash()
	var col: Color = Color.WHITE
	if bots.has(attacker):
		col = bots[attacker].color.lightened(0.35)
	if absorbed > 0:
		b.shield_flash = 1.0
		if not multiplayer.is_server():
			b.barrier = maxf(0.0, b.barrier - absorbed)
		if absorbed >= amount:
			col = Color("9ff3ff") # fully blocked by the shield
	Fx.damage_number(fx_above, b.position, amount, col)
	if not quiet:
		Fx.sparks(fx_above, b.position - dir * b.def.radius * 0.5, Color("ffe8a3"), dir if dir != Vector2.ZERO else Vector2.UP, 10)
		Sfx.play("hit", 0.1)
	else:
		Fx.sparks(fx_above, b.position, Color("d2bcff"), Vector2.UP, 4)
	if b.is_local:
		_shake(0.35 if not quiet else 0.12)
		hud.damage_vignette()
	elif attacker == local_id:
		_shake(0.08)


@rpc("authority", "call_local", "reliable")
func _fx_death(id: int, pos: Vector2, attacker: int, st: Dictionary, fell: bool = false) -> void:
	stats = st
	var b: Bot = bots.get(id)
	if b == null:
		return
	if not multiplayer.is_server():
		b.set_alive(false)
	b.hp = 0.0
	if fell:
		_fall_fx(b, pos)
		hud.killfeed(attacker, id, true)
		return
	Fx.explosion(fx_above, pos, b.def.color, true)
	Fx.burst(fx_above, pos, b.def.color, 14, 380.0, 1.0, 0.7, "dot", 180.0, Vector2.RIGHT, false, 300.0)
	# Scorch mark left on the floor
	var scorch := Sprite2D.new()
	scorch.texture = Fx.t("soft")
	scorch.modulate = Color(0.02, 0.02, 0.06, 0.6)
	scorch.scale = Vector2.ONE * 1.8
	scorch.position = pos
	fx_below.add_child(scorch)
	var tw := scorch.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(scorch, "modulate:a", 0.0, 2.0)
	tw.tween_callback(scorch.queue_free)
	Sfx.play("boom_big", 0.05)
	_shake(0.75)
	hud.killfeed(attacker, id)


## A bot tumbling into a hole: it spins, shrinks and fades into the dark.
func _fall_fx(b: Bot, pos: Vector2) -> void:
	var holder := Node2D.new()
	holder.position = pos
	floor_layer.add_child(holder)
	for spr in [b.base_spr, b.head_spr]:
		var g := Sprite2D.new()
		g.texture = spr.texture
		g.scale = spr.scale
		g.rotation = spr.rotation
		holder.add_child(g)
	var tw := holder.create_tween().set_parallel(true)
	tw.tween_property(holder, "scale", Vector2.ONE * 0.15, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(holder, "rotation", 5.0, 0.7)
	tw.tween_property(holder, "modulate", Color(0.15, 0.15, 0.3, 0.0), 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(holder.queue_free)
	Fx.ring(fx_below, pos, Color(Levels.data().accent, 0.8), 40.0, 8.0, 0.6)
	Fx.burst(fx_above, pos, b.def.color, 10, 160.0, 0.6, 0.5, "spark", 180.0)
	Sfx.play("fall", 0.05)
	_shake(0.35)


@rpc("authority", "call_local", "reliable")
func _fx_respawn(id: int, pos: Vector2) -> void:
	var b: Bot = bots.get(id)
	if b == null:
		return
	b.position = pos
	b.target_pos = pos
	if not multiplayer.is_server():
		b.set_alive(true)
		b.shield = GC.SPAWN_SHIELD
	var col: Color = b.color
	Fx.ring(fx_below, pos, col, 110.0, 20.0, 0.45)
	Fx.flash(fx_above, pos, Color(col, 0.7), 80.0, 0.3)
	Fx.burst(fx_above, pos, col, 16, 220.0, 0.5, 0.4, "dot", 180.0)
	Sfx.play("spawn", 0.05)


@rpc("authority", "call_local", "reliable")
func _fx_projectile(pid: int, kind: String, owner_id: int, pos: Vector2, dir: Vector2) -> void:
	var b: Bot = bots.get(owner_id)
	var p := Projectile.new()
	p.game = self
	p.setup(pid, kind, owner_id, pos, dir, b.def.color if b else Color.WHITE)
	proj_layer.add_child(p)
	projectiles[pid] = p


@rpc("authority", "call_local", "reliable")
func _fx_projectile_end(pid: int, pos: Vector2, hit_id: int) -> void:
	var p: Projectile = projectiles.get(pid)
	projectiles.erase(pid)
	var kind := "bolt"
	var col := Color.WHITE
	if p:
		kind = p.kind
		col = p.color
		p.queue_free()
	if kind == "orb":
		var splash: float = GC.bot("volta").attack.splash
		Fx.ring(fx_below, pos, col, 10.0, splash + 20.0, 0.3)
		Fx.flash(fx_above, pos, Color(col.lightened(0.3), 0.9), splash * 1.4, 0.2)
		Fx.burst(fx_above, pos, col, 14, 300.0, 0.4, 0.4, "spark", 180.0)
		Sfx.play("boom_small", 0.1, -3.0)
	else:
		Fx.flash(fx_above, pos, Color(col, 0.8), 22.0, 0.1)
		Fx.burst(fx_above, pos, col.lightened(0.3), 6, 220.0, 0.2, 0.35, "spark", 70.0, Vector2.UP)
