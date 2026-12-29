extends CanvasLayer
## In-match HUD: player cards with scores, timer, countdown, ability bar,
## kill feed, damage vignette and the results screen.

var game: Node
var root: Control
var timer_label: Label
var timer_panel: PanelContainer
var center_label: Label
var sub_label: Label
var cards := {} # peer id -> {score: Label}
var feed: VBoxContainer
var ability: Control
var vignette: ColorRect
var hint: Label
var results: Control
var _last_count := -1
var _dead_t := 0.0
var _hint_t := 7.0
var _low_time_beeped := -1
var _vig := 0.0
var resign_btn: Button
var confirm: Control
var menu_open := false # resign dialog is up: local input is paused


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UI.theme()
	add_child(root)

	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5));
	COLOR = vec4(1.0, 0.18, 0.3, smoothstep(0.35, 0.85, d) * amount);
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	vignette.material = m
	root.add_child(vignette)

	# Top bar
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 44
	top.offset_right = -44
	top.offset_top = 8
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var ids: Array = game.bots.keys()
	ids.sort_custom(func(a, b): return game.bots[a].slot < game.bots[b].slot)
	var left_box := HBoxContainer.new()
	left_box.add_theme_constant_override("separation", 6)
	left_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var right_box := HBoxContainer.new()
	right_box.add_theme_constant_override("separation", 6)
	right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if game.mode == "teams":
		for t in 2:
			var members := ids.filter(func(i): return game.bots[i].team == t)
			(left_box if t == 0 else right_box).add_child(_team_card(t, members))
	elif ids.size() <= 2:
		if ids.size() > 0:
			left_box.add_child(_card(ids[0], true))
		if ids.size() > 1:
			right_box.add_child(_card(ids[1], false))
	else:
		var half := int(ceil(ids.size() / 2.0))
		for i in ids.size():
			(left_box if i < half else right_box).add_child(_chip(ids[i]))
	top.add_child(left_box)
	var spacer1 := Control.new()
	spacer1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer1)
	timer_panel = PanelContainer.new()
	var tb := UI.box(Color(GC.C_PANEL, 0.9), GC.C_LINE, 22, 2)
	tb.content_margin_left = 26
	tb.content_margin_right = 26
	timer_panel.add_theme_stylebox_override("panel", tb)
	timer_label = UI.label("2:00", 36, GC.C_TEXT, UI.title_font(), 0)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.custom_minimum_size.x = 90
	if game.actions:
		timer_label.add_theme_font_size_override("font_size", 24)
		timer_label.custom_minimum_size.y = 44
		timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer_panel.add_child(timer_label)
	timer_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(timer_panel)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer2)
	top.add_child(right_box)

	feed = VBoxContainer.new()
	feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	feed.offset_left = -560
	feed.offset_right = -44
	feed.offset_top = 128
	feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(feed)

	center_label = UI.label("", 120, Color.WHITE, UI.title_font(), 18)
	center_label.set_anchors_preset(Control.PRESET_CENTER)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center_label.size = Vector2(800, 180)
	center_label.position = Vector2(-400, -130)
	center_label.pivot_offset = Vector2(400, 90)
	center_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(center_label)
	sub_label = UI.label("", 26, GC.C_MUTED, UI.bold_font(), 8)
	sub_label.set_anchors_preset(Control.PRESET_CENTER)
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label.size = Vector2(800, 40)
	sub_label.position = Vector2(-400, 40)
	root.add_child(sub_label)

	ability = Control.new()
	ability.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	ability.custom_minimum_size = Vector2(440, 64)
	ability.size = Vector2(440, 64)
	ability.position = Vector2(-220, -96)
	ability.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability.draw.connect(_draw_ability)
	root.add_child(ability)

	hint = UI.label("WASD move  ·  Mouse aim  ·  Left-click attack  ·  Right-click / Space special", 17, GC.C_MUTED, UI.bold_font(), 6)
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size = Vector2(900, 26)
	hint.position = Vector2(-450, -26)
	root.add_child(hint)

	# Resign button under the timer (Esc / Android back also opens it)
	resign_btn = UI.button("RESIGN", open_resign_menu)
	resign_btn.custom_minimum_size = Vector2(112, 34)
	resign_btn.add_theme_font_size_override("font_size", 15)
	resign_btn.add_theme_color_override("font_color", GC.C_MUTED)
	resign_btn.focus_mode = Control.FOCUS_NONE
	resign_btn.tooltip_text = "Give up this match (Esc)"
	resign_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	resign_btn.offset_left = -56
	resign_btn.offset_right = 56
	resign_btn.offset_top = 80
	resign_btn.offset_bottom = 114
	root.add_child(resign_btn)
	game.touch.pass_through.append(resign_btn)
	get_tree().quit_on_go_back = false


func _exit_tree() -> void:
	get_tree().quit_on_go_back = true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_toggle_resign_menu()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_toggle_resign_menu()


func _toggle_resign_menu() -> void:
	if menu_open:
		close_resign_menu()
	else:
		open_resign_menu()


func open_resign_menu() -> void:
	if menu_open or results or not game.can_resign():
		return
	menu_open = true
	game.touch.set_enabled(false)
	confirm = Control.new()
	confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(confirm)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.1, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 0)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)
	var tl := UI.label("RESIGN?", 46, GC.C_RED, UI.title_font(), 12)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(tl)
	var sides := {}
	for id in game.bots:
		var b: Bot = game.bots[id]
		if not b.gone:
			sides[b.team if game.mode == "teams" else id] = true
	var info := "Your bot leaves the arena and you watch the rest of the match."
	if game.mode == "teams":
		var mates := 0
		for id in game.bots:
			var b: Bot = game.bots[id]
			if not b.gone and b != game.my_bot and b.team == game.my_bot.team:
				mates += 1
		if mates > 0:
			info = "Your bot leaves the arena. Your team plays on without you."
		else:
			info = "Your team has nobody left, so the other team wins."
	elif sides.size() <= 2:
		info = "Your opponent wins the match."
	var il := UI.label(info, 19, GC.C_MUTED, UI.bold_font())
	il.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	il.custom_minimum_size.x = 440
	vb.add_child(il)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	vb.add_child(row)
	var keep := UI.accent(UI.button("KEEP FIGHTING", close_resign_menu, 200), GC.C_CYAN)
	row.add_child(keep)
	keep.grab_focus.call_deferred()
	row.add_child(UI.accent(UI.button("RESIGN", _confirm_resign, 150), GC.C_RED))
	panel.pivot_offset = Vector2(240, 90)
	panel.scale = Vector2.ONE * 0.9
	panel.create_tween().tween_property(panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_resign_menu() -> void:
	if confirm:
		confirm.queue_free()
		confirm = null
	if not menu_open:
		return
	menu_open = false
	if game.phase != "over" and game.my_bot and not game.my_bot.gone and not game.actions:
		game.touch.set_enabled(true)


func _confirm_resign() -> void:
	close_resign_menu()
	game.request_resign()


## The local player resigned: switch to watching.
func on_local_resigned() -> void:
	close_resign_menu()
	game.touch.set_enabled(false)
	ability.visible = false


## Small scoreboard chip for crowded free-for-all matches.
func _chip(id: int) -> Control:
	var b: Bot = game.bots[id]
	var col: Color = b.color
	var pc := PanelContainer.new()
	var sb := UI.box(Color(GC.C_PANEL, 0.9), col.darkened(0.1) if not b.is_local else Color.WHITE, 14, 2)
	sb.content_margin_left = 6
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	pc.add_child(hb)
	hb.add_child(_portrait(b.bot_id, col, 34))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -6)
	var n := UI.label(b.pname.substr(0, 8), 12, col.lerp(Color.WHITE, 0.5), UI.bold_font())
	vb.add_child(n)
	var score := UI.label("0", 24, Color.WHITE, UI.title_font(), 6)
	vb.add_child(score)
	hb.add_child(vb)
	cards[id] = {"score": score, "panel": pc, "ids": [id]}
	return pc


## Team score card with member portraits.
func _team_card(t: int, members: Array) -> Control:
	var col: Color = GC.TEAM_COLORS[t]
	var pc := PanelContainer.new()
	var sb := UI.box(Color(GC.C_PANEL, 0.9), col.darkened(0.15), 18, 2)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	pc.add_child(hb)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 2)
	var mine: bool = game.my_bot != null and game.my_bot.team == t
	info.add_child(UI.label(GC.TEAM_NAMES[t] + " TEAM" + ("  (you)" if mine else ""), 16, col.lightened(0.2), UI.title_font()))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for id in members:
		row.add_child(_portrait(game.bots[id].bot_id, col, 30))
	info.add_child(row)
	var score := UI.label("0", 44, col.lightened(0.1), UI.title_font(), 8)
	score.custom_minimum_size.x = 50
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if t == 0:
		hb.add_child(info)
		hb.add_child(score)
	else:
		hb.add_child(score)
		hb.add_child(info)
	cards["team%d" % t] = {"score": score, "panel": pc, "ids": members}
	return pc


func _card(id: int, left_side: bool) -> Control:
	var b: Bot = game.bots[id]
	var col: Color = b.color
	var pc := PanelContainer.new()
	var sb := UI.box(Color(GC.C_PANEL, 0.9), col.darkened(0.2), 18, 2)
	sb.content_margin_left = 10
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	if not left_side:
		sb.content_margin_left = 18
		sb.content_margin_right = 10
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	pc.add_child(hb)
	var portrait := _portrait(b.bot_id, col, 56)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", -4)
	var n := UI.label(b.pname + ("  (you)" if b.is_local else ""), 18, Color.WHITE, UI.bold_font())
	var r := UI.label(b.def.name + " · " + b.def.role, 14, col.lightened(0.2), UI.bold_font())
	info.add_child(n)
	info.add_child(r)
	var score := UI.label("0", 44, col.lightened(0.1), UI.title_font(), 8)
	score.custom_minimum_size.x = 44
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if left_side:
		hb.add_child(portrait)
		hb.add_child(info)
		hb.add_child(score)
	else:
		hb.add_child(score)
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hb.add_child(info)
		hb.add_child(portrait)
	cards[id] = {"score": score, "panel": pc, "ids": [id]}
	return pc


static func _portrait(bot_id: String, col: Color, sz: int) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(sz, sz)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.draw.connect(func():
		var c := Vector2(sz, sz) / 2.0
		holder.draw_circle(c, sz / 2.0, col.darkened(0.55))
		holder.draw_arc(c, sz / 2.0 - 1.5, 0, TAU, 40, col, 3.0, true)
		var bt := GC.base_tex(bot_id)
		var ht := GC.head_tex(bot_id)
		var s := sz * 1.05
		holder.draw_set_transform(c, -PI / 2.0, Vector2.ONE)
		holder.draw_texture_rect(bt, Rect2(-s / 2.0, -s / 2.0, s, s), false)
		holder.draw_texture_rect(ht, Rect2(-s / 2.0, -s / 2.0, s, s), false)
		holder.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE))
	return holder


func _process(delta: float) -> void:
	# Scores
	for key in cards:
		var total := 0
		for id in cards[key].ids:
			total += int(game.stats.get(id, {}).get("kills", 0))
		var txt := str(total)
		var l: Label = cards[key].score
		if l.text != txt:
			l.text = txt
			l.pivot_offset = l.size / 2.0
			l.scale = Vector2.ONE * 1.6
			l.create_tween().tween_property(l, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Timer (Actions mode: round and planning seconds)
	if game.actions:
		var rt := "ROUND %d/%d" % [maxi(1, game.round_no), Net.rounds]
		if game.phase == "plan":
			rt += "  ·  %d" % ceili(game.time_left)
		elif game.phase == "resolve":
			rt += "  ·  GO"
		timer_label.text = rt
	else:
		timer_label.text = GC.fmt_time(game.time_left)
	var low: bool = (game.phase == "play" and game.time_left <= 10.0) or (game.phase == "plan" and game.time_left <= 3.0)
	timer_label.add_theme_color_override("font_color", GC.C_RED if low else GC.C_TEXT)
	if low:
		var sec := int(ceil(game.time_left))
		if sec != _low_time_beeped:
			_low_time_beeped = sec
			Sfx.play("beep", 0.0, -8.0)
			timer_panel.pivot_offset = timer_panel.size / 2.0
			timer_panel.scale = Vector2.ONE * 1.12
			timer_panel.create_tween().tween_property(timer_panel, "scale", Vector2.ONE, 0.25)
	# Countdown
	match game.phase:
		"wait":
			_set_center("", "Waiting for players…")
		"countdown":
			var n := int(ceil(game.countdown))
			if n != _last_count and n > 0:
				_last_count = n
				_pop_center(str(n), GC.C_TEXT)
				Sfx.play("beep", 0.0)
			sub_label.text = ""
		"play":
			if _last_count != 0:
				_last_count = 0
				_pop_center("FIGHT!", GC.C_GOLD)
				Sfx.play("go", 0.0)
				var tw := center_label.create_tween()
				tw.tween_interval(0.6)
				tw.tween_property(center_label, "modulate:a", 0.0, 0.3)
	# Respawn message for the local player
	var me: Bot = game.my_bot
	var live: bool = game.phase in ["play", "plan", "resolve"]
	if me and me.gone and live:
		sub_label.text = "You resigned · watching the match"
	elif me and not me.alive and game.actions and live:
		sub_label.text = "Rebooting · back next round"
	elif game.actions and live:
		sub_label.text = ""
	elif me and not me.alive and game.phase == "play":
		_dead_t += delta
		var left := maxf(0.0, GC.RESPAWN_TIME - _dead_t)
		sub_label.text = "Rebooting in %.1f…" % left
	elif game.phase == "play":
		_dead_t = 0.0
		sub_label.text = ""
	# Vignette fade
	_vig = maxf(0.0, _vig - delta * 2.0)
	(vignette.material as ShaderMaterial).set_shader_parameter("amount", _vig)
	# Control hint fades out after a few seconds (hidden on touch)
	_hint_t -= delta
	hint.modulate.a = clampf(_hint_t, 0.0, 1.0)
	if (game.touch and game.touch.active) or game.actions:
		hint.visible = false
		ability.visible = false
	ability.queue_redraw()
	resign_btn.visible = game.can_resign() and results == null
	# Fade HUD pieces that sit on top of a bot so the action is never hidden
	var xf := get_viewport().get_canvas_transform()
	var pieces: Array = [timer_panel, ability, resign_btn]
	for key in cards:
		pieces.append(cards[key].panel)
	for c in pieces:
		var r: Rect2 = (c as Control).get_global_rect().grow(16)
		var covered := false
		for id in game.bots:
			var b: Bot = game.bots[id]
			if b.alive and r.has_point(xf * b.position):
				covered = true
		c.modulate.a = move_toward(c.modulate.a, 0.3 if covered else 1.0, delta * 5.0)


## Actions mode: a new planning round begins.
func on_round_start() -> void:
	_last_count = 0
	_pop_center("ROUND %d" % game.round_no, GC.C_GOLD)
	var tw := center_label.create_tween()
	tw.tween_interval(0.7)
	tw.tween_property(center_label, "modulate:a", 0.0, 0.3)
	Sfx.play("beep", 0.0, -4.0)


## Actions mode: everyone's moves play out.
func on_resolve_start() -> void:
	_pop_center("ACTION!", GC.C_CYAN)
	var tw := center_label.create_tween()
	tw.tween_interval(0.4)
	tw.tween_property(center_label, "modulate:a", 0.0, 0.25)


func _set_center(t: String, sub: String) -> void:
	center_label.text = t
	sub_label.text = sub


func _pop_center(t: String, col: Color) -> void:
	center_label.text = t
	center_label.modulate = Color(1, 1, 1, 1)
	center_label.add_theme_color_override("font_color", col)
	center_label.scale = Vector2.ONE * 1.8
	center_label.create_tween().tween_property(center_label, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw_ability() -> void:
	var me: Bot = game.my_bot
	if me == null:
		return
	var col: Color = me.def.color
	var slots := [
		{"key": "LMB", "name": me.def.attack.name, "cd": me.cd_attack, "max": me.def.attack.cd},
		{"key": "RMB", "name": me.def.special.name, "cd": me.cd_special, "max": me.def.special.cd},
	]
	var f := UI.bold_font()
	for i in 2:
		var s: Dictionary = slots[i]
		var r := Rect2(i * 228.0, 0, 212.0, 56.0)
		var ready: bool = s.cd <= 0.01
		var sb := UI.box(Color(GC.C_PANEL, 0.88), col if ready and i == 1 else GC.C_LINE, 14, 2)
		ability.draw_style_box(sb, r)
		if not ready:
			var frac: float = clampf(s.cd / s.max, 0.0, 1.0)
			ability.draw_rect(Rect2(r.position + Vector2(3, 3), Vector2((r.size.x - 6) * (1.0 - frac), r.size.y - 6)), Color(col, 0.18))
		var kb := Rect2(r.position + Vector2(10, 12), Vector2(50, 32))
		ability.draw_style_box(UI.box(col if ready else GC.C_PANEL_HI, Color.TRANSPARENT, 8, 0), kb)
		ability.draw_string(f, kb.position + Vector2(0, 22), s.key, HORIZONTAL_ALIGNMENT_CENTER, kb.size.x, 15, GC.C_INK if ready else GC.C_MUTED)
		ability.draw_string(f, r.position + Vector2(72, 35), s.name, HORIZONTAL_ALIGNMENT_LEFT, 130, 18, Color.WHITE if ready else GC.C_MUTED)
		if not ready and s.max > 1.0:
			ability.draw_string(f, r.position + Vector2(r.size.x - 50, 35), "%.1f" % s.cd, HORIZONTAL_ALIGNMENT_RIGHT, 40, 16, GC.C_MUTED)


func damage_vignette() -> void:
	_vig = 0.55


func killfeed(attacker: int, victim: int, fell: bool = false) -> void:
	var a: Bot = game.bots.get(attacker)
	var v: Bot = game.bots.get(victim)
	if v == null:
		return
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(Color(GC.C_PANEL, 0.85), Color.TRANSPARENT, 10, 0))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_END
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.autowrap_mode = TextServer.AUTOWRAP_OFF
	rt.scroll_active = false
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_override("normal_font", UI.bold_font())
	rt.add_theme_font_size_override("normal_font_size", 17)
	var vc: String = v.color.to_html(false)
	if a and a != v:
		var ac: String = a.color.to_html(false)
		var verb := "knocked" if fell else "scrapped"
		var tail := "  [color=#9aa3d6]into the pit[/color]" if fell else ""
		rt.text = "[color=#%s]%s[/color]  [color=#9aa3d6]%s[/color]  [color=#%s]%s[/color]%s" % [ac, a.pname, verb, vc, v.pname, tail]
	elif fell:
		rt.text = "[color=#%s]%s[/color] [color=#9aa3d6]fell into the pit[/color]" % [vc, v.pname]
	else:
		rt.text = "[color=#%s]%s[/color] [color=#9aa3d6]short-circuited[/color]" % [vc, v.pname]
	pc.add_child(rt)
	_feed_add(pc)
	pc.modulate.a = 0.0
	var tw := pc.create_tween()
	tw.tween_property(pc, "modulate:a", 1.0, 0.15)
	tw.tween_interval(4.0)
	tw.tween_property(pc, "modulate:a", 0.0, 0.5)
	tw.tween_callback(pc.queue_free)
	if v.is_local:
		_dead_t = 0.0
	if a and a.is_local and a != v:
		_pop_center("SCRAPPED!", a.color)
		center_label.modulate.a = 1.0
		var t2 := center_label.create_tween()
		t2.tween_interval(0.5)
		t2.tween_property(center_label, "modulate:a", 0.0, 0.3)


func _feed_add(pc: Control) -> void:
	feed.add_child(pc)
	while feed.get_child_count() > 5:
		var old := feed.get_child(0)
		feed.remove_child(old)
		old.queue_free()


## Short message in the kill feed (e.g. someone disconnected).
func notice(text: String) -> void:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(Color(GC.C_PANEL, 0.85), Color.TRANSPARENT, 10, 0))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_END
	pc.add_child(UI.label(text, 17, GC.C_MUTED, UI.bold_font()))
	_feed_add(pc)
	var tw := pc.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(pc, "modulate:a", 0.0, 0.5)
	tw.tween_callback(pc.queue_free)


# ------------------------------------------------------------------ results
func show_results(stats: Dictionary, reason: String, can_rematch: bool) -> void:
	close_resign_menu()
	if results:
		results.queue_free()
	center_label.text = ""
	sub_label.text = ""
	ability.visible = false
	results = Control.new()
	results.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(results)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.1, 0.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	results.add_child(dim)
	dim.create_tween().tween_property(dim, "color:a", 0.72, 0.4)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	results.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	# Decide the outcome from the local player's view
	var me: int = game.local_id
	var ids: Array = game.bots.keys()
	var teams: bool = game.mode == "teams"
	var kills := func(id): return int(stats.get(id, {}).get("kills", 0))
	# Actions mode has few KOs, so damage dealt breaks ties
	var score := func(id): return kills.call(id) * 100000 + (int(stats.get(id, {}).get("dmg", 0)) if game.actions else 0)
	ids.sort_custom(func(a, b):
		if teams and game.bots[a].team != game.bots[b].team:
			return game.bots[a].team < game.bots[b].team
		return score.call(a) > score.call(b))
	var title := "DRAW"
	var tcol := GC.C_CYAN
	var winners := []
	if teams:
		var ts := [0, 0]
		var tsc := [0, 0]
		var present := [false, false] # team still has a bot in the arena
		for id in ids:
			ts[game.bots[id].team] += kills.call(id)
			tsc[game.bots[id].team] += score.call(id)
			if not game.bots[id].gone:
				present[game.bots[id].team] = true
		var sub := "%s %d  –  %d %s" % [GC.TEAM_NAMES[0], ts[0], ts[1], GC.TEAM_NAMES[1]]
		var wt := -1
		if present[0] != present[1]:
			wt = 0 if present[0] else 1 # the other team resigned or left
		elif tsc[0] != tsc[1]:
			wt = 0 if tsc[0] > tsc[1] else 1
			if ts[0] == ts[1]:
				sub += "  ·  won on damage"
		if wt >= 0:
			winners = ids.filter(func(i): return game.bots[i].team == wt)
			if game.my_bot:
				title = "VICTORY!" if game.my_bot.team == wt else "DEFEAT"
				tcol = GC.C_GOLD if game.my_bot.team == wt else GC.C_RED
			else:
				title = GC.TEAM_NAMES[wt] + " WINS"
				tcol = GC.TEAM_COLORS[wt]
		if reason == "":
			reason = sub
	else:
		var best := -1
		# Players who resigned or left can't win, unless nobody is left at all
		var contenders := ids.filter(func(i): return not game.bots[i].gone)
		if contenders.is_empty():
			contenders = ids
		for id in contenders:
			var k: int = score.call(id)
			if k > best:
				best = k
				winners = [id]
			elif k == best:
				winners.append(id)
		if winners.size() == 1:
			if winners[0] == me:
				title = "VICTORY!"
				tcol = GC.C_GOLD
			else:
				title = "%s WINS" % game.bots[winners[0]].pname.to_upper() if ids.size() > 2 else "DEFEAT"
				tcol = GC.C_RED if ids.size() == 2 else game.bots[winners[0]].color
	if reason.begins_with("Everyone") or reason.begins_with("Your opponent"):
		tcol = GC.C_MUTED
	var tl := UI.label(title, 58 if ids.size() <= 4 else 46, tcol, UI.title_font(), 14)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(tl)
	if reason != "":
		var rl := UI.label(reason, 20, GC.C_MUTED, UI.bold_font())
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(rl)

	var compact := ids.size() > 4
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 4 if compact else 10)
	for h in ["", "PLAYER", "KOs", "FALLS", "DAMAGE"]:
		var hl := UI.label(h, 15, GC.C_MUTED, UI.bold_font())
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(hl)
	for id in ids:
		var b: Bot = game.bots[id]
		var st: Dictionary = stats.get(id, {})
		var col: Color = b.color
		grid.add_child(_portrait(b.bot_id, col, 36 if compact else 52))
		var nb := VBoxContainer.new()
		nb.add_theme_constant_override("separation", -4)
		var star := "  ★" if id in winners and (teams or winners.size() == 1) else ""
		var tag := "  (resigned)" if game.resigned.has(id) else ""
		nb.add_child(UI.label(b.pname + star + ("  (you)" if b.is_local else "") + tag, 18 if compact else 22, Color.WHITE if not b.gone else GC.C_MUTED, UI.bold_font()))
		if not compact:
			nb.add_child(UI.label(b.def.name, 14, col, UI.bold_font()))
		nb.custom_minimum_size.x = 220
		grid.add_child(nb)
		for v in [st.get("kills", 0), st.get("deaths", 0), st.get("dmg", 0)]:
			var l := UI.label(str(v), 22 if compact else 30, col.lightened(0.15), UI.title_font(), 6)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.custom_minimum_size.x = 80
			grid.add_child(l)
	var gc := CenterContainer.new()
	gc.add_child(grid)
	vb.add_child(gc)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	vb.add_child(row)
	var is_host: bool = multiplayer.is_server() and (Net.practice or Net.is_online())
	if can_rematch and is_host:
		var rb := UI.accent(UI.button("REMATCH", _on_rematch, 180))
		row.add_child(rb)
		rb.grab_focus.call_deferred()
		row.add_child(UI.button("LOBBY", func(): Net.back_to_lobby(), 140))
	elif can_rematch and Net.is_online():
		var wl := UI.label("Waiting for host to start a rematch…", 18, GC.C_MUTED, UI.bold_font())
		row.add_child(wl)
	row.add_child(UI.button("MAIN MENU", func(): Net.leave(), 180))

	panel.pivot_offset = Vector2(320, 150)
	panel.scale = Vector2.ONE * 0.85
	panel.modulate.a = 0.0
	var tw := panel.create_tween().set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.25)


func _on_rematch() -> void:
	Net.start_match()
