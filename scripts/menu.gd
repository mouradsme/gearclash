extends Control
## Main menu: bot select, host / join / practice, and the pre-match lobby.

var cards := {}
var detail: VBoxContainer
var side: VBoxContainer
var status_label: Label
var name_edit: LineEdit
var code_edit: LineEdit
var start_btn: Button
var players_box: VBoxContainer
var nearby_box: VBoxContainer
var state := "home"
var _t := 0.0
var gears: Array = []


func _ready() -> void:
	theme = UI.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_layout()
	Net.players_changed.connect(_on_players_changed)
	Net.status.connect(_on_status)
	Net.connected_ok.connect(func(): _set_state("lobby"))
	Net.hosts_changed.connect(_refresh_nearby)
	Net.session_ended.connect(func(r): _set_state("home"); _on_status(r, true))
	_select(Net.local_bot, false)
	_set_state("lobby" if not Net.players.is_empty() and (Net.practice or Net.is_online()) else "home")
	if Net.last_end_reason != "":
		_on_status(Net.last_end_reason, true)
		Net.last_end_reason = ""
	# Fade in
	var fade := ColorRect.new()
	fade.color = GC.C_BG
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	var tw := fade.create_tween()
	tw.tween_property(fade, "color:a", 0.0, 0.4)
	tw.tween_callback(fade.queue_free)


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.color = GC.C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var floor_tex := TextureRect.new()
	floor_tex.texture = GC.tex("res://assets/arena/floor.svg")
	floor_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	floor_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	floor_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	floor_tex.modulate = Color(1, 1, 1, 0.45)
	add_child(floor_tex)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	float v = smoothstep(0.2, 1.0, distance(UV, vec2(0.35, 0.4)));
	COLOR = vec4(0.04, 0.05, 0.12, 0.35 + v * 0.55);
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	shade.material = m
	add_child(shade)
	for g in [[Vector2(1210, 690), 420.0, 0.10], [Vector2(-40, 720), 260.0, 0.07], [Vector2(1120, -40), 200.0, 0.06]]:
		var s := TextureRect.new()
		s.texture = GC.tex("res://assets/ui/logo_gear.svg")
		s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		s.size = Vector2(g[1], g[1])
		s.pivot_offset = s.size / 2.0
		s.position = g[0] - s.size / 2.0
		s.modulate = Color(1, 1, 1, g[2])
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(s)
		gears.append(s)
	var motes := CPUParticles2D.new()
	motes.position = Vector2(640, 360)
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(700, 380)
	motes.amount = 50
	motes.lifetime = 7.0
	motes.preprocess = 7.0
	motes.texture = Fx.t("dot")
	motes.material = Fx.add_mat()
	motes.gravity = Vector2(0, -10)
	motes.initial_velocity_max = 14
	motes.spread = 180
	motes.scale_amount_min = 0.1
	motes.scale_amount_max = 0.25
	motes.color_ramp = Fx._ramp([Color(1, 0.8, 0.5, 0.0), Color(1, 0.8, 0.5, 0.4), Color(0.5, 0.8, 1.0, 0.0)])
	add_child(motes)


func _build_layout() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + k, 48)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 34)
	margin.add_child(cols)

	# Left column: logo + bot select
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 14)
	cols.add_child(left)
	var logo_row := HBoxContainer.new()
	logo_row.add_theme_constant_override("separation", 16)
	left.add_child(logo_row)
	var logo := TextureRect.new()
	logo.texture = GC.tex("res://assets/ui/logo_gear.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.custom_minimum_size = Vector2(84, 84)
	logo.pivot_offset = Vector2(42, 42)
	logo.name = "Logo"
	logo_row.add_child(logo)
	var tbox := VBoxContainer.new()
	tbox.add_theme_constant_override("separation", -8)
	tbox.alignment = BoxContainer.ALIGNMENT_CENTER
	logo_row.add_child(tbox)
	var title := UI.label("GEARCLASH", 64, Color.WHITE, UI.title_font(), 14)
	title.add_theme_color_override("font_shadow_color", Color(GC.C_GOLD, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 5)
	title.add_theme_constant_override("shadow_offset_x", 0)
	tbox.add_child(title)
	tbox.add_child(UI.label("bot arena brawler  ·  up to 8 players", 20, GC.C_MUTED, UI.bold_font()))

	var pick := UI.label("CHOOSE YOUR BOT", 18, GC.C_GOLD, UI.title_font())
	left.add_child(pick)
	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 16)
	left.add_child(cards_row)
	for id in GC.BOT_IDS:
		var c := _bot_card(id)
		cards_row.add_child(c)
	var dp := PanelContainer.new()
	left.add_child(dp)
	detail = VBoxContainer.new()
	detail.add_theme_constant_override("separation", 8)
	dp.add_child(detail)
	left.add_child(_how_to_play())

	# Right column: play panel
	var rp := PanelContainer.new()
	rp.custom_minimum_size = Vector2(390, 0)
	cols.add_child(rp)
	side = VBoxContainer.new()
	side.add_theme_constant_override("separation", 12)
	rp.add_child(side)


func _bot_card(id: String) -> Control:
	var d: Dictionary = GC.bot(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(206, 214)
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): Sfx.play("click"); _select(id, true))
	var art := Control.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(_draw_card_art.bind(art, id))
	b.add_child(art)
	var glow := TextureRect.new()
	glow.texture = Fx.t("soft")
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.size = Vector2(180, 180)
	glow.position = Vector2(13, -8)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(glow)
	var shadow := TextureRect.new()
	shadow.texture = GC.tex("res://assets/bots/shadow.svg")
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow.size = Vector2(120, 120)
	shadow.position = Vector2(43, 30)
	shadow.modulate.a = 0.8
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(shadow)
	var pivot := Node2D.new()
	pivot.position = Vector2(103, 82)
	art.add_child(pivot)
	var base := Sprite2D.new()
	base.texture = GC.base_tex(id)
	base.scale = Vector2.ONE * (150.0 / 256.0)
	base.rotation = -PI / 2.0
	pivot.add_child(base)
	var head := Sprite2D.new()
	head.texture = GC.head_tex(id)
	head.scale = base.scale
	head.rotation = -PI / 2.0
	pivot.add_child(head)
	var name_l := UI.label(d.name, 26, Color.WHITE, UI.title_font(), 8)
	name_l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.offset_top = -64
	name_l.offset_bottom = -32
	b.add_child(name_l)
	var role_l := UI.label(d.role.to_upper(), 14, d.color.lightened(0.25), UI.bold_font())
	role_l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	role_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role_l.offset_top = -34
	role_l.offset_bottom = -12
	b.add_child(role_l)
	cards[id] = {"btn": b, "art": art, "glow": glow, "pivot": pivot, "head": head}
	return b


func _draw_card_art(art: Control, id: String) -> void:
	if id == Net.local_bot:
		art.draw_style_box(UI.box(Color.TRANSPARENT, GC.bot(id).color, 14, 4), Rect2(Vector2.ZERO, art.size).grow(-1))


func _how_to_play() -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UI.box(Color(GC.C_PANEL, 0.6), Color(GC.C_LINE, 0.6), 18, 2))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	var head := HBoxContainer.new()
	head.add_child(UI.label("HOW TO PLAY", 15, GC.C_GOLD, UI.title_font()))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(UI.label("2-minute deathmatch  ·  most KOs wins", 15, GC.C_MUTED, UI.bold_font()))
	vb.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	for row in [["KEYBOARD", "WASD move  ·  mouse aim  ·  left-click attack  ·  right-click / Space special"],
			["TOUCH", "stick moves  ·  hold ATTACK (auto-aims)  ·  drag SKILL to aim"]]:
		grid.add_child(UI.label(row[0], 13, GC.C_CYAN, UI.title_font()))
		grid.add_child(UI.label(row[1], 15, GC.C_TEXT))
	vb.add_child(grid)
	return pc


func _select(id: String, notify: bool) -> void:
	Net.local_bot = id
	if notify:
		Net.set_local_bot(id)
	for k in cards:
		var b: Button = cards[k].btn
		b.button_pressed = k == id
		var d: Dictionary = GC.bot(k)
		var sb := UI.box(Color(GC.C_PANEL, 0.92) if k != id else d.color.darkened(0.7), GC.C_LINE if k != id else d.color, 16, 2)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, sb)
	_build_detail(id)


func _build_detail(id: String) -> void:
	for c in detail.get_children():
		c.queue_free()
	var d: Dictionary = GC.bot(id)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 28)
	detail.add_child(hb)
	# Stat bars
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 6)
	stats.custom_minimum_size.x = 250
	hb.add_child(stats)
	for k in d.stats:
		var row := HBoxContainer.new()
		var l := UI.label(k.to_upper(), 14, GC.C_MUTED, UI.bold_font())
		l.custom_minimum_size.x = 78
		row.add_child(l)
		var bars := HBoxContainer.new()
		bars.add_theme_constant_override("separation", 4)
		for i in 5:
			var r := Panel.new()
			r.custom_minimum_size = Vector2(28, 12)
			r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r.add_theme_stylebox_override("panel", UI.box(d.color if i < d.stats[k] else Color(GC.C_PANEL_HI, 0.8), Color.TRANSPARENT, 4, 0))
			bars.add_child(r)
		row.add_child(bars)
		stats.add_child(row)
	# Abilities
	var ab := VBoxContainer.new()
	ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ab.add_theme_constant_override("separation", 2)
	hb.add_child(ab)
	for pair in [["ATTACK", d.attack], ["SPECIAL", d.special]]:
		var head := HBoxContainer.new()
		head.add_child(UI.label(pair[0] + "  ", 13, d.color.lightened(0.2), UI.title_font()))
		head.add_child(UI.label(pair[1].name, 19, Color.WHITE, UI.bold_font()))
		if pair[0] == "SPECIAL":
			head.add_child(UI.label("   %ds cooldown" % int(pair[1].cd), 14, GC.C_MUTED, UI.bold_font()))
		ab.add_child(head)
		var desc := UI.label(pair[1].desc, 16, GC.C_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ab.add_child(desc)


# ------------------------------------------------------------------ side panel
func _set_state(s: String) -> void:
	state = s
	for c in side.get_children():
		c.queue_free()
	start_btn = null
	players_box = null
	nearby_box = null
	Net.scanning = s == "home"
	if s == "home":
		_build_home()
	else:
		_build_lobby()


func _section(t: String) -> Label:
	return UI.label(t, 15, GC.C_GOLD, UI.title_font())


func _build_home() -> void:
	side.add_child(_section("PILOT NAME"))
	name_edit = LineEdit.new()
	name_edit.text = Net.local_name
	name_edit.max_length = 14
	name_edit.custom_minimum_size.y = 48
	name_edit.text_changed.connect(func(t): Net.local_name = t.strip_edges() if t.strip_edges() != "" else "Player")
	side.add_child(name_edit)
	side.add_child(_gap(6))
	side.add_child(_section("PLAY ONLINE"))
	side.add_child(UI.accent(UI.button("HOST MATCH", _on_host)))
	var jr := HBoxContainer.new()
	jr.add_theme_constant_override("separation", 8)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "Room code or IP"
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.custom_minimum_size.y = 52
	code_edit.text_submitted.connect(func(_t): _on_join())
	jr.add_child(code_edit)
	jr.add_child(UI.accent(UI.button("JOIN", _on_join, 96), GC.C_CYAN))
	side.add_child(jr)
	nearby_box = VBoxContainer.new()
	nearby_box.add_theme_constant_override("separation", 6)
	side.add_child(nearby_box)
	_refresh_nearby()
	side.add_child(_gap(6))
	side.add_child(_section("SOLO"))
	side.add_child(UI.button("PRACTICE VS BOTS", _on_practice))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(sp)
	status_label = UI.label("", 16, GC.C_MUTED, UI.bold_font())
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(status_label)
	var help := UI.label("Up to %d players. Matches hosted on the same Wi-Fi or hotspot show up above by themselves; otherwise type the room code. Over the internet the host forwards UDP port %d and shares their public IP." % [GC.MAX_PLAYERS, GC.PORT], 13, Color(GC.C_MUTED, 0.75))
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(help)


func _build_lobby() -> void:
	var hosting := multiplayer.is_server()
	if Net.practice:
		side.add_child(_section("PRACTICE LOBBY"))
		side.add_child(UI.label("Add bots, pick a mode, then start.", 15, GC.C_MUTED, UI.bold_font()))
	elif hosting:
		var ip := Net.lan_ip()
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", -2)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(_section("ROOM CODE"))
		vb.add_child(UI.label(Net.make_code(ip), 40, Color.WHITE, UI.title_font(), 10))
		var ips: Array = Net.lan_ips()
		ips.erase(ip)
		var more := ("   (also " + ", ".join(ips) + ")") if not ips.is_empty() else ""
		var ipl := UI.label("or IP  %s:%d%s" % [ip, GC.PORT, more], 14, GC.C_MUTED, UI.bold_font())
		ipl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(ipl)
		hb.add_child(vb)
		var cb := UI.button("COPY", func(): DisplayServer.clipboard_set(Net.make_code(ip)); _on_status("Code copied to clipboard.", false), 90)
		cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(cb)
		side.add_child(hb)
	else:
		side.add_child(_section("CONNECTED"))
		side.add_child(UI.label("The host picks the mode and starts the match.", 15, GC.C_MUTED, UI.bold_font()))
	# Mode
	side.add_child(_section("MODE"))
	var mr := HBoxContainer.new()
	mr.add_theme_constant_override("separation", 8)
	for m in [["ffa", "FREE-FOR-ALL"], ["teams", "TAG TEAMS"]]:
		var b := UI.button(m[1], func(): Net.set_mode(m[0]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 44
		b.disabled = not hosting
		b.name = "Mode_" + m[0]
		mr.add_child(b)
	side.add_child(mr)
	# Play style: real-time or turn-based Actions
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 8)
	for st in [["realtime", "REAL-TIME"], ["actions", "ACTIONS"]]:
		var b := UI.button(st[1], func(): Net.set_style(st[0]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 40
		b.disabled = not hosting
		b.name = "Style_" + st[0]
		b.tooltip_text = "Classic real-time brawl" if st[0] == "realtime" else "Turn-based: everyone plans one move, then all moves play out together"
		sr.add_child(b)
	side.add_child(sr)
	var opt := HBoxContainer.new()
	opt.name = "ActionOpts"
	opt.add_theme_constant_override("separation", 6)
	for o in [["PlanLabel", func(s): Net.cycle_plan_time(s)], ["RoundsLabel", func(s): Net.cycle_rounds(s)]]:
		var a := _small_btn("◀", "", o[1].bind(-1))
		a.disabled = not hosting
		opt.add_child(a)
		var l := UI.label("", 15, Color.WHITE, UI.bold_font())
		l.name = o[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt.add_child(l)
		var z := _small_btn("▶", "", o[1].bind(1))
		z.disabled = not hosting
		opt.add_child(z)
	side.add_child(opt)
	# Arena
	side.add_child(_section("ARENA"))
	var ar := HBoxContainer.new()
	ar.add_theme_constant_override("separation", 8)
	var prev := _small_btn("◀", "Previous arena", func(): Net.cycle_level(-1))
	prev.disabled = not hosting
	prev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ar.add_child(prev)
	var map := Control.new()
	map.name = "ArenaMap"
	map.custom_minimum_size = Vector2(128, 72)
	map.draw.connect(_draw_arena_map.bind(map))
	ar.add_child(map)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", -2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var an := UI.label("", 20, Color.WHITE, UI.title_font())
	an.name = "ArenaName"
	info.add_child(an)
	var ad := UI.label("", 13, GC.C_MUTED, UI.bold_font())
	ad.name = "ArenaDesc"
	ad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ad.custom_minimum_size.x = 120
	info.add_child(ad)
	ar.add_child(info)
	var nxt := _small_btn("▶", "Next arena", func(): Net.cycle_level(1))
	nxt.disabled = not hosting
	nxt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ar.add_child(nxt)
	side.add_child(ar)
	# Players
	var ph := HBoxContainer.new()
	var pl := _section("PLAYERS")
	pl.name = "PlayersHeader"
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph.add_child(pl)
	if hosting:
		var ab := UI.accent(UI.button("+ ADD BOT", func(): Net.add_ai_bot(), 130), GC.C_GREEN)
		ab.custom_minimum_size.y = 38
		ab.name = "AddBot"
		ph.add_child(ab)
	side.add_child(ph)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	players_box = VBoxContainer.new()
	players_box.add_theme_constant_override("separation", 6)
	players_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(players_box)
	status_label = UI.label("", 15, GC.C_MUTED, UI.bold_font())
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(status_label)
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 8)
	if hosting:
		start_btn = UI.accent(UI.button("START MATCH", func(): Net.start_match()))
		start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		br.add_child(start_btn)
	var lb := UI.button("LEAVE", func(): Net.leave(false); _set_state("home"), 110)
	if not hosting:
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.add_child(lb)
	side.add_child(br)
	_refresh_players()
	_update_start()


func _small_btn(text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(36, 34)
	b.add_theme_font_size_override("font_size", 16)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): Sfx.play("click"); cb.call())
	return b


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _refresh_players() -> void:
	if players_box == null:
		return
	for c in players_box.get_children():
		c.queue_free()
	var hosting := multiplayer.is_server()
	var me := multiplayer.get_unique_id()
	var teams := Net.mode == "teams"
	var ids := Net.players.keys()
	ids.sort_custom(func(a, b):
		if teams and Net.players[a].team != Net.players[b].team:
			return Net.players[a].team < Net.players[b].team
		return Net.players[a].slot < Net.players[b].slot)
	var HUDs := preload("res://scripts/hud.gd")
	for id in ids:
		var p: Dictionary = Net.players[id]
		var col := GC.player_color(p, Net.mode)
		var pc := PanelContainer.new()
		var sb := UI.box(Color(col.darkened(0.78), 0.92), col.darkened(0.25) if id != me else col, 12, 2)
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		pc.add_theme_stylebox_override("panel", sb)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		pc.add_child(hb)
		hb.add_child(HUDs._portrait(p.bot, col, 36))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", -6)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tag := "  (you)" if id == me else ("  BOT" if p.ai else "")
		vb.add_child(UI.label(p.name + tag, 17, Color.WHITE, UI.bold_font()))
		var sub: String = GC.bot(p.bot).name + ("  ·  " + GC.TEAM_NAMES[p.team] if teams else "")
		vb.add_child(UI.label(sub, 13, col.lightened(0.2), UI.bold_font()))
		hb.add_child(vb)
		if teams and (hosting or id == me):
			hb.add_child(_small_btn("⇄", "Switch team", func(): Net.swap_team(id)))
		if hosting and p.ai:
			hb.add_child(_small_btn("↻", "Change chassis", func(): Net.cycle_ai_bot(id)))
		if hosting and id != me:
			hb.add_child(_small_btn("✕", "Remove bot" if p.ai else "Kick player", func(): Net.remove_player(id)))
		players_box.add_child(pc)
	if Net.players.size() < GC.MAX_PLAYERS and not hosting:
		players_box.add_child(UI.label("Waiting for more players…", 15, GC.C_MUTED, UI.bold_font()))
	var hdr := side.find_child("PlayersHeader", true, false)
	if hdr:
		hdr.text = "PLAYERS  %d/%d" % [Net.players.size(), GC.MAX_PLAYERS]
	var ab := side.find_child("AddBot", true, false)
	if ab:
		ab.disabled = Net.is_full()
	var lvd: Dictionary = Levels.data(Net.level)
	var an: Label = side.find_child("ArenaName", true, false)
	if an:
		an.text = "%s  %d/%d" % [lvd.name, Net.level + 1, Levels.count()]
		an.add_theme_color_override("font_color", lvd.accent.lerp(Color.WHITE, 0.35))
		(side.find_child("ArenaDesc", true, false) as Label).text = lvd.desc
		(side.find_child("ArenaMap", true, false) as Control).queue_redraw()
	var opts: Control = side.find_child("ActionOpts", true, false)
	if opts:
		opts.visible = Net.style == "actions"
		(side.find_child("PlanLabel", true, false) as Label).text = "PLAN  %ds" % Net.plan_time
		(side.find_child("RoundsLabel", true, false) as Label).text = "ROUNDS  %d" % Net.rounds
	for m in ["ffa", "teams", "realtime", "actions"]:
		var b: Button = side.find_child(("Style_" if m in ["realtime", "actions"] else "Mode_") + m, true, false)
		if b:
			var on: bool = Net.mode == m or Net.style == m
			var col2 := GC.C_GOLD if on else GC.C_PANEL_HI
			if on:
				UI.accent(b)
			else:
				for st in ["normal", "hover", "pressed", "disabled"]:
					b.remove_theme_stylebox_override(st)
				for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
					b.remove_theme_color_override(c)
			if on and not hosting:
				b.add_theme_stylebox_override("disabled", UI.box(col2, col2.darkened(0.45), 12, 2, 5))
				b.add_theme_color_override("font_disabled_color", GC.C_INK)


## Tiny top-down map of the selected arena: walls, crates, pylons and holes.
func _draw_arena_map(c: Control) -> void:
	var lv: Dictionary = Levels.data(Net.level)
	var sz := c.size
	var k := minf(sz.x / GC.WORLD.x, sz.y / GC.WORLD.y)
	var off := (sz - GC.WORLD * k) / 2.0
	c.draw_style_box(UI.box(Color(GC.C_BG.lerp(lv.tint, 0.08), 1.0), lv.accent.darkened(0.3), 6, 2), Rect2(off, GC.WORLD * k))
	for h in lv.holes:
		if h.has("rect"):
			var r: Rect2 = h.rect
			c.draw_rect(Rect2(off + r.position * k, r.size * k), Color(0, 0, 0, 0.9))
			c.draw_rect(Rect2(off + r.position * k, r.size * k), GC.C_GOLD, false, 1.0)
		else:
			c.draw_circle(off + h.c * k, h.r * k, Color(0, 0, 0, 0.9))
			c.draw_arc(off + h.c * k, h.r * k, 0, TAU, 24, GC.C_GOLD, 1.0, true)
	for b in lv.blocks:
		var hs := GC.BLOCK_HALF * k
		c.draw_rect(Rect2(off + b * k - Vector2(hs, hs), Vector2(hs, hs) * 2.0), Color("5a648f"))
	for p in lv.pillars:
		c.draw_circle(off + p * k, GC.PILLAR_R * k, GC.C_CYAN)
	for i in 2:
		c.draw_circle(off + GC.SPAWNS[i] * k, 3.0, GC.TEAM_COLORS[i])


func _update_start() -> void:
	if start_btn:
		start_btn.disabled = not Net.can_start()
		start_btn.text = Net.start_reason()


## Matches found on the local network, one tap to join.
func _refresh_nearby() -> void:
	if nearby_box == null or not is_instance_valid(nearby_box):
		return
	for c in nearby_box.get_children():
		c.queue_free()
	if Net.found.is_empty():
		var l := UI.label("Looking for matches on your Wi-Fi…", 14, Color(GC.C_MUTED, 0.8), UI.bold_font())
		nearby_box.add_child(l)
		return
	for k in Net.found:
		var h: Dictionary = Net.found[k]
		var what := "ACTIONS" if h.style == "actions" else "REAL-TIME"
		var txt := "%s's match  ·  %d/%d  ·  %s" % [String(h.name).to_upper(), h.players, h.max, what]
		if not h.same:
			txt = "OTHER VERSION  ·  " + txt
		elif h.in_game:
			txt += "  (in progress)"
		var target := "%s:%d" % [h.ip, h.port]
		var b := UI.button(txt, func(): code_edit.text = target; Net.join_game(target))
		b.custom_minimum_size.y = 44
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.custom_minimum_size.x = 0
		b.tooltip_text = txt
		b.disabled = h.in_game or h.players >= h.max or not h.same
		nearby_box.add_child(UI.accent(b, GC.C_GREEN) if not b.disabled else b)


func _exit_tree() -> void:
	Net.scanning = false


# ------------------------------------------------------------------ actions
func _on_host() -> void:
	if Net.host_game() == OK:
		_set_state("lobby")


func _on_join() -> void:
	if code_edit.text.strip_edges() == "":
		_on_status("Type the host's room code (like K7Q2-MX9) or IP address.", true)
		return
	Net.join_game(code_edit.text)


func _on_practice() -> void:
	Net.start_practice()
	_set_state("lobby")


func _on_players_changed() -> void:
	_refresh_players()
	_update_start()


func _on_status(msg: String, is_error: bool) -> void:
	if status_label and is_instance_valid(status_label):
		status_label.text = msg
		status_label.add_theme_color_override("font_color", GC.C_RED if is_error else GC.C_GREEN)


func _process(delta: float) -> void:
	_t += delta
	for i in gears.size():
		gears[i].rotation += delta * (0.08 if i % 2 == 0 else -0.12)
	var logo := find_child("Logo", true, false)
	if logo:
		logo.rotation = sin(_t * 0.8) * 0.15
	for k in cards:
		var sel: bool = k == Net.local_bot
		var cd: Dictionary = cards[k]
		cd.glow.modulate = Color(GC.bot(k).color, 0.4 if sel else 0.12)
		cd.pivot.position.y = 82.0 + (sin(_t * 3.0) * 3.0 if sel else 0.0)
		cd.head.rotation = -PI / 2.0 + (sin(_t * 1.7) * 0.35 if sel else 0.0)
		cd.art.queue_redraw()
