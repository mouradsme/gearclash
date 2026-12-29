extends Node2D
## Actions mode: the local player's planning tools. A bar of moves at the
## bottom (JUMP, ATTACK, SKILL, GUARD, LOCK IN); tap or click the arena to
## place the move; a preview shows what it will do. Works with mouse, touch
## and keys 1-4 / Enter.

var game: Node
var kind := ""
var target := Vector2.INF
var locked := false
var layer: CanvasLayer
var panel: PanelContainer
var status: Label
var buttons := {}
var lock_btn: Button
var _t := 0.0


func _ready() -> void:
	z_index = 16
	layer = CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UI.theme()
	layer.add_child(root)
	panel = PanelContainer.new()
	var sb := UI.box(Color(GC.C_PANEL, 0.92), GC.C_LINE, 16, 2)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = -10
	panel.offset_bottom = -10
	root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	status = UI.label("", 16, GC.C_MUTED, UI.bold_font())
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	var keys := ["1", "2", "3", "4"]
	var i := 0
	for k in ["jump", "attack", "skill", "guard"]:
		var b := UI.button("", _pick.bind(k), 128)
		b.custom_minimum_size.y = 58
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = GC.ACTIONS[k].desc + "  [" + keys[i] + "]"
		buttons[k] = b
		row.add_child(b)
		i += 1
	var sep := Control.new()
	sep.custom_minimum_size.x = 6
	row.add_child(sep)
	lock_btn = UI.accent(UI.button("LOCK IN", _toggle_lock, 150), GC.C_GREEN)
	lock_btn.custom_minimum_size.y = 58
	lock_btn.focus_mode = Control.FOCUS_NONE
	row.add_child(lock_btn)
	panel.visible = false


func _me() -> Bot:
	return game.my_bot


func _can_plan() -> bool:
	var me := _me()
	return game.phase == "plan" and me != null and me.alive and not me.gone and not game.hud.menu_open


func on_plan_start() -> void:
	kind = ""
	target = Vector2.INF
	locked = false
	_refresh()
	if "--plantest" in OS.get_cmdline_user_args() and game.round_no == 1:
		_plan_test()


## Testing: press JUMP, then click on the arena like a player would.
func _plan_test() -> void:
	await get_tree().create_timer(0.8).timeout
	_pick("jump")
	await get_tree().create_timer(0.5).timeout
	var me := _me()
	var spot: Vector2 = me.position + Vector2(600, 40)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = get_canvas_transform() * spot
	Input.parse_input_event(ev)


func on_resolve() -> void:
	panel.visible = false


func _pick(k: String) -> void:
	if not _can_plan():
		return
	if k == "skill" and _me().skill_rounds > 0:
		return
	kind = k
	locked = false
	if k == "guard":
		target = _me().position
	elif k == "jump" and target != Vector2.INF and target.distance_to(_me().position) > _me().def.jump:
		target = Vector2.INF
	_send()


func _toggle_lock() -> void:
	if not _can_plan():
		return
	if kind == "":
		kind = "guard"
		target = _me().position
	if target == Vector2.INF:
		return
	locked = not locked
	_send()


func _send() -> void:
	if kind != "" and target != Vector2.INF:
		var p: Dictionary = game.sanitize_plan(_me(), kind, target)
		target = p.target
		game.submit_plan(p.kind, p.target, locked)
	_refresh()


func _refresh() -> void:
	var me := _me()
	panel.visible = _can_plan()
	if not panel.visible:
		return
	for k in buttons:
		var b: Button = buttons[k]
		var label: String = GC.ACTIONS[k].name
		if k == "skill":
			label = me.def.special.name.to_upper()
			b.disabled = me.skill_rounds > 0
			if b.disabled:
				label += "\n(recharging)"
		elif k == "jump":
			label += "\n%d range" % int(me.def.jump)
		b.text = label
		for st in ["normal", "hover", "pressed", "disabled"]:
			b.remove_theme_stylebox_override(st)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.remove_theme_color_override(c)
		if k == kind:
			UI.accent(b, me.def.color.lightened(0.15))
	lock_btn.text = "LOCKED ✓" if locked else "LOCK IN"
	lock_btn.disabled = kind != "" and target == Vector2.INF
	if locked:
		status.text = "Locked in. Waiting for the others… (%d ready)" % game.ready_count
	elif kind == "":
		status.text = "Plan your move: pick an action"
	elif target == Vector2.INF:
		status.text = "Tap the arena: " + ("where to land" if kind == "jump" else "where to aim")
	else:
		status.text = GC.ACTIONS[kind].desc + "  Then LOCK IN."


func _unhandled_input(event: InputEvent) -> void:
	if not _can_plan():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1:
				_pick("jump")
			KEY_2:
				_pick("attack")
			KEY_3:
				_pick("skill")
			KEY_4:
				_pick("guard")
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_toggle_lock()
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# Taps arrive here as emulated clicks, so buttons on the bar get them first
		if kind == "" or kind == "guard":
			kind = "jump"
		target = get_canvas_transform().affine_inverse() * event.position
		locked = false
		_send()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta
	if panel.visible != _can_plan():
		_refresh()
	elif locked and panel.visible:
		status.text = "Locked in. Waiting for the others… (%d ready)" % game.ready_count
	queue_redraw()


# ------------------------------------------------------------------ preview
func _draw() -> void:
	if not _can_plan():
		return
	var me := _me()
	var col: Color = me.def.color.lightened(0.2)
	var pos := me.position
	var aim := target
	if aim == Vector2.INF and kind != "" and not game.touch.in_use:
		aim = get_global_mouse_position() # hover preview on desktop
	# Jump reach is always shown faintly so you can plan around it
	var jr: float = me.def.jump
	draw_arc(pos, jr, 0, TAU, 72, Color(col, 0.5 if kind == "jump" else 0.18), 2.0 if kind == "jump" else 1.5, true)
	if kind == "":
		return
	if aim == Vector2.INF:
		return
	var p: Dictionary = game.sanitize_plan(me, kind, aim)
	var t: Vector2 = p.target
	var dir := (t - pos).normalized() if t.distance_to(pos) > 1.0 else Vector2.from_angle(me.aim)
	var a := 0.55 if target == Vector2.INF else 0.95
	match p.kind:
		"jump":
			var mid := (pos + t) / 2.0 + Vector2(0, -minf(90.0, pos.distance_to(t) * 0.35))
			var pts := PackedVector2Array()
			for i in 17:
				var k := i / 16.0
				pts.append(pos.lerp(mid, k).lerp(mid.lerp(t, k), k))
			draw_polyline(pts, Color(col, a), 3.0, true)
			var bad := Levels.in_hole(t, me.def.radius * 0.45)
			var lc := GC.C_RED if bad else col
			draw_circle(t, me.def.radius + 6.0, Color(lc, 0.18))
			draw_arc(t, me.def.radius + 6.0, 0, TAU, 40, Color(lc, a), 3.0, true)
			if bad:
				draw_string(UI.bold_font(), t + Vector2(-60, -me.def.radius - 14.0), "INTO THE PIT!", HORIZONTAL_ALIGNMENT_CENTER, 120, 14, GC.C_RED)
		"attack":
			var reach := 160.0 if me.bot_id == "rivet" else (520.0 if me.bot_id == "zip" else 560.0)
			var end := pos + dir * reach
			if me.bot_id == "rivet":
				draw_line(pos, end, Color(col, a), 5.0, true)
				draw_arc(end - dir * 40.0, 60.0, dir.angle() - 0.9, dir.angle() + 0.9, 16, Color(col, a), 4.0, true)
			else:
				var shots := 3 if me.bot_id == "zip" else 2
				for i in shots:
					var off := dir.orthogonal() * (i - (shots - 1) / 2.0) * 10.0
					draw_dashed_line(pos + off + dir * me.def.radius, end + off, Color(col, a), 2.5, 10.0, true)
			_arrow(end, dir, Color(col, a))
		"skill":
			var sp: Dictionary = me.def.special
			match me.bot_id:
				"rivet":
					draw_circle(pos, sp.radius, Color(col, 0.14))
					draw_arc(pos, sp.radius, 0, TAU, 64, Color(col, a), 3.0, true)
				"zip":
					var end: Vector2 = pos + dir * sp.dist
					var side: Vector2 = dir.orthogonal() * (me.def.radius + 4.0)
					draw_colored_polygon(PackedVector2Array([pos + side, end + side, end - side, pos - side]), Color(col, 0.16))
					_arrow(end, dir, Color(col, a))
				"volta":
					var dist: float = minf(sp.range, pos.distance_to(t))
					var c: Vector2 = pos + dir * dist
					draw_dashed_line(pos, c, Color(col, 0.6), 3.0, 12.0, true)
					draw_circle(c, sp.radius, Color(col, 0.14))
					draw_arc(c, sp.radius, 0, TAU, 64, Color(col, a), 3.0, true)
		"guard":
			var pts := PackedVector2Array()
			for i in 7:
				pts.append(pos + Vector2.from_angle(TAU * i / 6.0 + _t) * (me.def.radius + 16.0))
			draw_polyline(pts, Color("9ff3ff"), 4.0, true)


func _arrow(tip: Vector2, dir: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([tip + dir * 16.0, tip + dir.orthogonal() * 12.0, tip - dir.orthogonal() * 12.0]), col)
