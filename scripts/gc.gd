class_name GC
extends RefCounted
## Shared constants, palette and bot definitions for Gearclash.

const PORT := 7777
const MATCH_TIME := 120.0
const COUNTDOWN := 3.0
const RESPAWN_TIME := 2.5
const SPAWN_SHIELD := 1.5
const SNAP_EVERY := 2 # physics frames between snapshots (60 Hz / 2 = 30 Hz)
const MAX_PLAYERS := 8
const AI_ID_BASE := 1000 # AI bots use ids from here up (never real peer ids)
const SHIELD_DELAY := 3.0 # seconds without damage before a shield recharges
const SHIELD_REGEN := 16.0 # shield points per second while recharging
const BUFF_TIME := 10.0 # seconds a damage or armor pickup lasts
const PICKUP_EVERY := 7.0 # seconds between pickup spawns
const PICKUP_MAX := 3 # pickups on the floor at once

## Power-ups that appear on the floor. weight = how often each kind shows up.
const PICKUPS := {
	"heal": {"name": "REPAIR KIT", "text": "+60 HP", "color": Color("5df2a0"), "weight": 30},
	"reset": {"name": "OVERCLOCK", "text": "COOLDOWNS RESET", "color": Color("ffd34d"), "weight": 22},
	"power": {"name": "POWER CORE", "text": "DAMAGE +50%", "color": Color("ff5d73"), "weight": 24},
	"armor": {"name": "AEGIS PLATE", "text": "ARMOR UP", "color": Color("7ad7ff"), "weight": 24},
}
const HEAL_AMOUNT := 60.0

# Actions mode (turn-based): everyone plans one move, then all moves play out together
const PLAN_TIMES := [5, 8, 10, 15, 20] # seconds to plan, chosen by the host
const ROUND_COUNTS := [6, 10, 15, 20]
const JUMP_TIME := 0.55 # seconds a jump is in the air
const RESOLVE_TIME := 2.3 # seconds the moves take to play out
const ACTIONS := {
	"jump": {"name": "JUMP", "desc": "Leap to a spot. Can't be hit in the air."},
	"attack": {"name": "ATTACK", "desc": "Fire your weapon at a spot after the jumps land."},
	"skill": {"name": "SKILL", "desc": "Use your special. Needs a round to recharge."},
	"guard": {"name": "GUARD", "desc": "Brace: take 60% less damage and no knockback."},
}

const WORLD := Vector2(1280, 720)
const ARENA := Rect2(30, 30, 1220, 660)

# Palette
const C_BG := Color("0f1228")
const C_PANEL := Color("1b2040")
const C_PANEL_HI := Color("2a3163")
const C_LINE := Color("3d4785")
const C_TEXT := Color("eef0ff")
const C_MUTED := Color("9aa3d6")
const C_GOLD := Color("ffb547")
const C_CYAN := Color("4cc9f0")
const C_RED := Color("ff5d73")
const C_GREEN := Color("5df2a0")
const C_INK := Color("141830")

## Player colors in free-for-all, one per lobby slot
const SLOT_COLORS := [Color("ffb547"), Color("4cc9f0"), Color("ff6fb5"), Color("9be564"),
	Color("c59bff"), Color("ff7b54"), Color("f4f1de"), Color("5ef2e0")]
## Tag-team colors and names
const TEAM_COLORS := [Color("ffb547"), Color("4cc9f0")]
const TEAM_NAMES := ["AMBER", "CYAN"]

## Spawn points: the first four are the left (amber) side, the last four the right (cyan) side
const SPAWNS_LEFT := [Vector2(150, 360), Vector2(170, 130), Vector2(170, 590), Vector2(290, 470)]
const SPAWNS_RIGHT := [Vector2(1130, 360), Vector2(1110, 590), Vector2(1110, 130), Vector2(990, 250)]
const SPAWNS := [Vector2(150, 360), Vector2(1130, 360), Vector2(170, 130), Vector2(1110, 590),
	Vector2(170, 590), Vector2(1110, 130), Vector2(290, 470), Vector2(990, 250)]

const BOT_NAMES := ["BOLT", "SPROCKET", "WIDGET", "COG", "FUSE", "PISTON", "DYNAMO", "GASKET", "SPARKY", "TORQUE"]

# Obstacle sizes. Where they stand depends on the level (see levels.gd).
const BLOCK_HALF := 44.0
const PILLAR_R := 33.0

const BOT_IDS := ["rivet", "zip", "volta"]

const BOTS := {
	"rivet": {
		"name": "RIVET", "role": "Bruiser", "color": Color("ff8a3d"),
		"hp": 170, "speed": 235.0, "radius": 27.0, "shield": 50, "jump": 200.0,
		"stats": {"Health": 5, "Shield": 4, "Power": 5, "Speed": 2, "Range": 1},
		"attack": {"name": "Haymaker", "desc": "Heavy close-range punch with knockback.", "cd": 0.55, "dmg": 22, "range": 78.0, "arc": 1.9, "knock": 420.0},
		"special": {"name": "Quake Slam", "desc": "Shockwave around Rivet that knocks back and stuns.", "cd": 6.0, "dmg": 30, "radius": 155.0, "knock": 700.0, "stun": 0.6},
	},
	"zip": {
		"name": "ZIP", "role": "Skirmisher", "color": Color("34dba1"),
		"hp": 100, "speed": 320.0, "radius": 22.0, "jump": 320.0,
		"stats": {"Health": 2, "Shield": 0, "Power": 3, "Speed": 5, "Range": 4},
		"attack": {"name": "Twin Zap", "desc": "Rapid-fire blaster bolts.", "cd": 0.17, "dmg": 7, "speed": 920.0, "life": 0.55},
		"special": {"name": "Blink Dash", "desc": "Untouchable dash that zaps anything it passes through.", "cd": 4.0, "dmg": 18, "dist": 270.0, "time": 0.16},
	},
	"volta": {
		"name": "VOLTA", "role": "Controller", "color": Color("a47aff"),
		"hp": 125, "speed": 255.0, "radius": 25.0, "shield": 35, "jump": 240.0,
		"stats": {"Health": 3, "Shield": 3, "Power": 4, "Speed": 3, "Range": 5},
		"attack": {"name": "Arc Orb", "desc": "Slow energy orb that bursts on impact.", "cd": 0.62, "dmg": 15, "speed": 540.0, "life": 1.1, "splash": 55.0},
		"special": {"name": "Tesla Field", "desc": "Electric zone that slows and shocks enemies inside.", "cd": 8.0, "dmg": 6, "radius": 118.0, "range": 240.0, "life": 3.2, "tick": 0.3, "slow": 0.45},
	},
}


## Display color of a player: team color in tag-team mode, slot color otherwise.
static func player_color(info: Dictionary, mode: String) -> Color:
	if mode == "teams":
		return TEAM_COLORS[int(info.get("team", 0)) % 2]
	return SLOT_COLORS[int(info.get("slot", 0)) % SLOT_COLORS.size()]


## Where a player starts the match.
static func start_spawn(info: Dictionary, mode: String, index_in_team: int) -> Vector2:
	if mode == "teams":
		var list: Array = SPAWNS_LEFT if int(info.get("team", 0)) == 0 else SPAWNS_RIGHT
		return list[index_in_team % list.size()]
	return SPAWNS[int(info.get("slot", 0)) % SPAWNS.size()]


static func bot(id: String) -> Dictionary:
	return BOTS.get(id, BOTS["rivet"])


static func tex(path: String) -> Texture2D:
	return load(path) as Texture2D


static func head_tex(id: String) -> Texture2D:
	return tex("res://assets/bots/%s_head.svg" % id)


static func base_tex(id: String) -> Texture2D:
	return tex("res://assets/bots/%s_base.svg" % id)


## True when a point (with a radius) overlaps any wall or obstacle.
static func solid_at(p: Vector2, r: float = 0.0) -> bool:
	if p.x - r < ARENA.position.x or p.y - r < ARENA.position.y or p.x + r > ARENA.end.x or p.y + r > ARENA.end.y:
		return true
	for b in Levels.blocks():
		if absf(p.x - b.x) < BLOCK_HALF + r and absf(p.y - b.y) < BLOCK_HALF + r:
			return true
	for c in Levels.pillars():
		if p.distance_to(c) < PILLAR_R + r:
			return true
	return false


## Cheap line-of-sight test by stepping along the segment.
static func clear_line(a: Vector2, b: Vector2) -> bool:
	var d := a.distance_to(b)
	var steps := int(d / 12.0) + 1
	for i in range(1, steps):
		if solid_at(a.lerp(b, float(i) / steps)):
			return false
	return true


static func fmt_time(t: float) -> String:
	var s := int(ceil(maxf(t, 0.0)))
	return "%d:%02d" % [s / 60, s % 60]
