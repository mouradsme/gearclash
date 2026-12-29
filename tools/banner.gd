extends Node
## Renders the README pictures from the game's own art:
##   Godot --path . res://tools/banner.tscn
## Writes docs/images/banner.png and one picture of each bot.

const SS := 2 # drawn this many times larger, then scaled down


func _ready() -> void:
	await _render("banner", Vector2i(1280, 480), _banner, false)
	for id in GC.BOT_IDS:
		await _render("bot_" + id, Vector2i(240, 240), _portrait.bind(id), true)
	get_tree().quit()


func _render(file: String, size: Vector2i, build: Callable, clear: bool) -> void:
	var vp := SubViewport.new()
	vp.size = size * SS
	vp.transparent_bg = clear
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node2D.new()
	root.scale = Vector2(SS, SS)
	vp.add_child(root)
	build.call(root)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if not clear:
		img.convert(Image.FORMAT_RGB8)
	img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	print("saved ", file, " ", error_string(img.save_png("res://docs/images/%s.png" % file)))
	vp.queue_free()


func _spr(root: Node2D, tex: Texture2D, pos: Vector2, width: float, rot := 0.0, col := Color.WHITE, add := false) -> void:
	var s := Sprite2D.new()
	s.texture = tex
	s.position = pos
	s.rotation = rot
	s.scale = Vector2.ONE * width / tex.get_width()
	s.modulate = col
	if add:
		s.material = Fx.add_mat()
	root.add_child(s)


func _bot(root: Node2D, id: String, pos: Vector2, width: float, rot: float) -> void:
	_spr(root, GC.tex("res://assets/bots/shadow.svg"), pos + Vector2(0, width * 0.07), width * 1.1)
	_spr(root, GC.base_tex(id), pos, width, rot)
	_spr(root, GC.head_tex(id), pos, width, rot)


func _portrait(root: Node2D, id: String) -> void:
	_spr(root, Fx.t("soft"), Vector2(120, 120), 240, 0, Color(GC.bot(id).color, 0.45))
	_bot(root, id, Vector2(120, 118), 190, -PI / 2)


func _banner(root: Node2D) -> void:
	_spr(root, GC.tex("res://assets/arena/floor.svg"), Vector2(640, 240), 1700)
	_spr(root, GC.tex("res://assets/ui/logo_gear.svg"), Vector2(640, 330), 560, 0.2, Color(1, 1, 1, 0.10))
	for q in [["rivet", 250.0], ["zip", 640.0], ["volta", 1030.0]]:
		_spr(root, Fx.t("soft"), Vector2(q[1], 335), 480, 0, Color(GC.bot(q[0]).color, 0.5), true)
	# Rivet's shockwave, Volta's orb and Zip's bolts
	_spr(root, Fx.t("ring"), Vector2(250, 335), 330, 0, Color(GC.bot("rivet").color, 0.8), true)
	_spr(root, Fx.t("field"), Vector2(1030, 335), 350, 0.4, Color(GC.bot("volta").color, 0.85), true)
	for p in [Vector2(566, 205), Vector2(714, 205)]:
		_spr(root, Fx.t("bolt"), p, 90, -PI / 2, GC.bot("zip").color.lightened(0.3), true)
	_bot(root, "rivet", Vector2(250, 335), 215, -0.35)
	_bot(root, "zip", Vector2(640, 345), 205, -PI / 2)
	_bot(root, "volta", Vector2(1030, 335), 215, PI + 0.35)
	var l := UI.label("GEARCLASH", 128, Color.WHITE, UI.title_font(), 30)
	l.add_theme_color_override("font_shadow_color", GC.C_GOLD)
	l.add_theme_constant_override("shadow_offset_y", 9)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(1280, 150)
	l.position = Vector2(0, 6)
	root.add_child(l)
	var s := UI.label("BOT ARENA BRAWLER  ·  UP TO 8 PLAYERS", 24, GC.C_GOLD, UI.title_font(), 12)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.size = Vector2(1280, 40)
	s.position = Vector2(0, 432)
	root.add_child(s)
