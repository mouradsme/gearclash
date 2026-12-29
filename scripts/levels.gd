class_name Levels
extends RefCounted
## Arena layouts. Every level uses the same spawn points (GC.SPAWNS*), so
## obstacles, holes and pickup spots keep clear of them.
## Holes are {"c": center, "r": radius} circles or {"rect": Rect2} trenches.

static var current := 0

const LIST := [
	{
		"name": "FOUNDRY", "desc": "The classic floor. Four crates, two pylons, no surprises.",
		"tint": Color(1, 1, 1), "accent": Color("4cc9f0"),
		"blocks": [Vector2(430, 230), Vector2(850, 230), Vector2(430, 490), Vector2(850, 490)],
		"pillars": [Vector2(640, 128), Vector2(640, 592)],
		"holes": [],
		"pickups": [Vector2(640, 360), Vector2(640, 250), Vector2(640, 470), Vector2(300, 250), Vector2(980, 470)],
	},
	{
		"name": "SINKHOLE", "desc": "A pit has opened in the middle. Knock rivals in for the KO.",
		"tint": Color(1.0, 0.86, 0.82), "accent": Color("ff7b54"),
		"blocks": [Vector2(520, 165), Vector2(760, 165), Vector2(520, 555), Vector2(760, 555)],
		"pillars": [Vector2(400, 360), Vector2(880, 360)],
		"holes": [{"c": Vector2(640, 360), "r": 105.0}],
		"pickups": [Vector2(640, 200), Vector2(640, 520), Vector2(300, 260), Vector2(980, 460)],
	},
	{
		"name": "CATWALKS", "desc": "Two trenches with narrow bridges. Hold the middle lane.",
		"tint": Color(0.82, 1.0, 0.9), "accent": Color("5df2a0"),
		"blocks": [Vector2(640, 360)],
		"pillars": [Vector2(640, 108), Vector2(640, 612)],
		"holes": [{"rect": Rect2(400, 190, 190, 70)}, {"rect": Rect2(690, 190, 190, 70)},
			{"rect": Rect2(400, 460, 190, 70)}, {"rect": Rect2(690, 460, 190, 70)}],
		"pickups": [Vector2(640, 225), Vector2(640, 495), Vector2(500, 360), Vector2(780, 360)],
	},
	{
		"name": "CROSSFIRE", "desc": "Four pits ring the centre. The best pickup sits right between them.",
		"tint": Color(0.95, 0.88, 1.06), "accent": Color("c59bff"),
		"blocks": [Vector2(360, 200), Vector2(920, 520)],
		"pillars": [Vector2(360, 565), Vector2(920, 155)],
		"holes": [{"c": Vector2(640, 205), "r": 58.0}, {"c": Vector2(640, 515), "r": 58.0},
			{"c": Vector2(475, 360), "r": 52.0}, {"c": Vector2(805, 360), "r": 52.0}],
		"pickups": [Vector2(640, 360), Vector2(300, 300), Vector2(980, 420), Vector2(470, 560), Vector2(810, 160)],
	},
	{
		"name": "GRIDLOCK", "desc": "A maze of crates. Corners, ambushes and short sightlines.",
		"tint": Color(0.86, 0.92, 1.12), "accent": Color("5ef2e0"),
		"blocks": [Vector2(400, 200), Vector2(640, 200), Vector2(880, 200), Vector2(400, 520), Vector2(640, 520),
			Vector2(880, 520), Vector2(520, 360), Vector2(760, 360)],
		"pillars": [],
		"holes": [],
		"pickups": [Vector2(640, 360), Vector2(520, 200), Vector2(760, 520), Vector2(640, 90), Vector2(640, 630)],
	},
	{
		"name": "THE RIFT", "desc": "A chasm splits the arena. Two bridges, no railings.",
		"tint": Color(1.1, 0.95, 0.76), "accent": Color("ffb547"),
		"blocks": [Vector2(420, 225), Vector2(860, 495)],
		"pillars": [Vector2(420, 560), Vector2(860, 160)],
		"holes": [{"rect": Rect2(605, 30, 70, 150)}, {"rect": Rect2(605, 270, 70, 180)}, {"rect": Rect2(605, 540, 70, 150)}],
		"pickups": [Vector2(640, 225), Vector2(640, 495), Vector2(480, 380), Vector2(800, 340)],
	},
]


static func data(i: int = -1) -> Dictionary:
	return LIST[clampi(current if i < 0 else i, 0, LIST.size() - 1)]


static func count() -> int:
	return LIST.size()


static func blocks() -> Array:
	return data().blocks


static func pillars() -> Array:
	return data().pillars


static func holes() -> Array:
	return data().holes


static func pickup_spots() -> Array:
	return data().pickups


## Is p over a hole? margin > 0 shrinks the holes (a bot only falls once its
## centre is well past the edge); margin < 0 grows them (for keeping clear).
static func in_hole(p: Vector2, margin: float = 0.0) -> bool:
	for h in holes():
		if h.has("rect"):
			var r: Rect2 = h.rect
			if r.grow(-margin).has_point(p):
				return true
		elif p.distance_to(h.c) < h.r - margin:
			return true
	return false
