extends RefCounted
## Simple practice opponent. Produces the same input dictionary a player sends.

var special_seq := 0
var _strafe := 1.0
var _strafe_t := 0.0
var _think_t := 0.0
var _aim_err := 0.0
var _stuck_t := 0.0
var _detour := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _move := Vector2.ZERO


var _target: Bot
var _retarget_t := 0.0


# ------------------------------------------------------------------ Actions mode
## Pick this round's move: {kind, target}. Same rules as a player.
func plan(me: Bot, game: Node) -> Dictionary:
	var foes: Array = game._enemies_of(me)
	var stay := {"kind": "guard", "target": me.position}
	if foes.is_empty():
		return stay
	var f: Bot = foes[0]
	for o in foes:
		if me.position.distance_to(o.position) < me.position.distance_to(f.position):
			f = o
	var d := me.position.distance_to(f.position)
	var sp: Dictionary = me.def.special
	var jump_r: float = me.def.jump
	# Hurt: hop onto a repair kit if one is in reach
	if me.hp < me.max_hp * 0.55:
		for k in game.pickups:
			var pu: Dictionary = game.pickups[k]
			if pu.kind == "heal" and me.position.distance_to(pu.pos) < jump_r:
				return {"kind": "jump", "target": pu.pos}
	if me.skill_rounds <= 0:
		match me.bot_id:
			"rivet":
				if d < sp.radius * 0.85:
					return {"kind": "skill", "target": f.position}
			"zip":
				if d > 80.0 and d < sp.dist and randf() < 0.7:
					return {"kind": "skill", "target": f.position}
			"volta":
				if d < sp.range + sp.radius * 0.5 and randf() < 0.75:
					return {"kind": "skill", "target": f.position}
	var reach := 150.0 if me.bot_id == "rivet" else (430.0 if me.bot_id == "zip" else 480.0)
	if d < reach and GC.clear_line(me.position, f.position) and randf() < 0.85:
		return {"kind": "attack", "target": f.position + Vector2(randf_range(-20, 20), randf_range(-20, 20))}
	if me.hp < me.max_hp * 0.3 and d < 220.0 and randf() < 0.4:
		return stay
	# Jump to a spot at a comfortable distance from the target, in sight, off the holes
	var want := 70.0 if me.bot_id == "rivet" else (260.0 if me.bot_id == "zip" else 320.0)
	var best := me.position
	var best_score := INF
	for i in 24:
		var c: Vector2 = me.position + Vector2.from_angle(TAU * i / 24.0) * jump_r * (0.55 + 0.45 * float(i % 2))
		if GC.solid_at(c, me.def.radius) or Levels.in_hole(c, -me.def.radius * 0.8):
			continue
		var score := absf(c.distance_to(f.position) - want)
		if not GC.clear_line(c, f.position):
			score += 160.0
		score += randf() * 30.0
		if score < best_score:
			best_score = score
			best = c
	return {"kind": "jump", "target": best}


## Steer away from holes: try the wanted direction, then gradually wider turns.
func _avoid_holes(me: Bot, mv: Vector2) -> Vector2:
	if Levels.holes().is_empty():
		return mv
	var margin: float = -me.def.radius * 0.6
	# Already teetering on an edge: back away from it first
	if Levels.in_hole(me.position, margin - 6.0):
		for i in 8:
			var d := Vector2.from_angle(TAU * i / 8.0)
			if not Levels.in_hole(me.position + d * 70.0, margin):
				return d
	if mv.length() < 0.1:
		return mv
	for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4]:
		var d := mv.normalized().rotated(turn)
		var ok := true
		for step in [35.0, 70.0]:
			if Levels.in_hole(me.position + d * step, margin):
				ok = false
		if ok:
			return d * mv.length()
	return Vector2.ZERO


func _want_pickup(me: Bot, pickups: Dictionary, foe_dist: float) -> Vector2:
	var best := Vector2.INF
	var best_d := INF
	for k in pickups:
		var pu: Dictionary = pickups[k]
		var d: float = me.position.distance_to(pu.pos)
		var reach := 230.0
		if pu.kind == "heal":
			if me.hp >= me.max_hp - 10.0:
				continue
			if me.hp < me.max_hp * 0.5:
				reach = 520.0
		if foe_dist < 140.0 and pu.kind != "heal":
			continue
		if d < reach and d < best_d:
			best_d = d
			best = pu.pos
	return best


## Pick the closest enemy, preferring ones in line of sight; stick to it for a moment.
func _pick_target(me: Bot, foes: Array) -> Bot:
	var best: Bot = null
	var best_score := INF
	for f in foes:
		var d: float = me.position.distance_to(f.position)
		if not GC.clear_line(me.position, f.position):
			d += 300.0
		if f == _target:
			d -= 80.0
		if d < best_score:
			best_score = d
			best = f
	return best


func think(delta: float, me: Bot, foes: Array, pickups: Dictionary = {}) -> Dictionary:
	var out := {"move": Vector2.ZERO, "aim": me.aim, "attack": false, "sseq": special_seq, "seq": 0}
	_retarget_t -= delta
	if _retarget_t <= 0.0 or _target == null or not is_instance_valid(_target) or not _target.alive or not _target in foes:
		_retarget_t = 0.6
		_target = _pick_target(me, foes)
	var foe := _target
	if foe == null or not foe.alive or not me.alive:
		return out
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(0.8, 2.0)
		_strafe = -_strafe if randf() < 0.6 else _strafe
	var to := foe.position - me.position
	var dist := to.length()
	var dir := to / maxf(dist, 1.0)
	var sight := GC.clear_line(me.position, foe.position)
	var want := 60.0
	match me.bot_id:
		"zip":
			want = 250.0
		"volta":
			want = 330.0
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.12
		var mv := Vector2.ZERO
		if not sight:
			mv = dir
		elif dist > want + 40.0:
			mv = dir + dir.orthogonal() * _strafe * 0.4
		elif dist < want - 40.0:
			mv = -dir + dir.orthogonal() * _strafe * 0.6
		else:
			mv = dir.orthogonal() * _strafe
		# Simple unsticking: if we barely moved, slide sideways for a bit
		if me.position.distance_to(_last_pos) < 6.0 and mv.length() > 0.1:
			_stuck_t += 0.12
		else:
			_stuck_t = 0.0
		if _stuck_t > 0.3:
			_detour = mv.orthogonal() * (1.0 if randf() < 0.5 else -1.0)
			_stuck_t = -0.5
		if _stuck_t < 0.0:
			mv = _detour
		_last_pos = me.position
		# Grab a nearby pickup when it's safe-ish (or when hurt and it's a repair kit)
		var pk := _want_pickup(me, pickups, dist)
		if pk != Vector2.INF:
			mv = (pk - me.position).normalized()
		mv = _avoid_holes(me, mv)
		_move = mv.normalized()
		_aim_err = randf_range(-0.12, 0.12)
	out.move = _move
	# Lead the target a little for projectiles
	var lead := Vector2.ZERO
	if me.bot_id != "rivet":
		var spd: float = me.def.attack.speed
		lead = foe.velocity * (dist / spd) * 0.6
	out.aim = (foe.position + lead - me.position).angle() + _aim_err
	var reach: float = 95.0 if me.bot_id == "rivet" else (520.0 if me.bot_id == "zip" else 560.0)
	out.attack = sight and dist < reach
	if me.cd_special <= 0.0 and sight:
		var use := false
		match me.bot_id:
			"rivet":
				use = dist < 120.0
			"zip":
				use = (dist > 380.0 and randf() < 0.02) or (me.hp < 35.0 and dist < 150.0)
			"volta":
				use = dist < 260.0 and randf() < 0.05
		if use:
			special_seq += 1
			if me.bot_id == "zip" and dist < 150.0:
				out.move = -dir
	out.sseq = special_seq
	return out
