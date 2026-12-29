extends CanvasLayer
## MOBA-style touch controls.
##  Left:  move stick. Rests bottom-left; a thumb anywhere in the lower-left zone
##         grabs it and it follows from there.
##  Right: ATTACK (big button). Hold to keep firing at the nearest enemy in
##         range; drag off-centre to aim by hand.
##         SKILL. Tap to cast at the nearest enemy (auto-aim); drag to aim (an
##         indicator shows in the arena), release to cast, or slide onto the
##         X that appears to cancel.

var move := Vector2.ZERO
var aim_vec := Vector2.ZERO # manual attack aim from dragging ATTACK (length 0..1)
var attacking := false
var special_count := 0 # bumped once per cast
var skill_dir := Vector2.ZERO # direction of the last cast; zero means auto-aim
var skill_aiming := false
var skill_aim := Vector2.ZERO # live drag while aiming the skill (length 0..1)
var skill_cancel := false
var cd_ratio := 0.0 # 0 = ready, 1 = just used
var cd_left := 0.0
var skill_name := ""
var accent := Color("ffb547")
var active := false
var in_use := false # true while touch (not the mouse) is driving the bot
var enabled := true
var pass_through: Array = [] # Controls whose taps go to the UI instead of the sticks

const STICK_R := 84.0
const AIM_R := 90.0
const DEAD := 18.0
var _move_idx := -1
var _atk_idx := -1
var _skill_idx := -1
var _move_origin := Vector2.ZERO
var _atk_origin := Vector2.ZERO
var _skill_origin := Vector2.ZERO
var _move_knob := Vector2.ZERO
var _atk_press_t := 0.0
var _skill_press_t := 0.0
var _denied_t := 0.0
var canvas: Control
var tex_base: Texture2D
var tex_knob: Texture2D
var tex_btn: Texture2D


func _ready() -> void:
	layer = 5
	tex_base = GC.tex("res://assets/ui/joy_base.svg")
	tex_knob = GC.tex("res://assets/ui/joy_knob.svg")
	tex_btn = GC.tex("res://assets/ui/btn_special.svg")
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_controls)
	add_child(canvas)
	active = (DisplayServer.is_touchscreen_available() and OS.has_feature("mobile")) or "--touch" in OS.get_cmdline_user_args()
	canvas.visible = active
	in_use = active
	if "--touchtest" in OS.get_cmdline_user_args():
		_touch_test.call_deferred()


## Testing aid: fake thumbs walking through every control.
func _touch_test() -> void:
	await get_tree().create_timer(4.0).timeout
	_fake(0, _stick_home(), true)
	_fake(0, _stick_home() + Vector2(70, -30), true, true)
	_fake(1, _attack_center(), true)
	await get_tree().create_timer(1.0).timeout
	_fake(1, _attack_center() + Vector2(-60, -40), true, true)
	await get_tree().create_timer(0.6).timeout
	_fake(1, _attack_center(), false)
	_fake(2, _skill_center(), true)
	_fake(2, _skill_center() + Vector2(-70, -50), true, true)
	await get_tree().create_timer(1.2).timeout
	_fake(2, _skill_center() + Vector2(-70, -50), false)
	await get_tree().create_timer(1.0).timeout
	_fake(0, _stick_home(), false)


func _fake(idx: int, pos: Vector2, pressed: bool, drag: bool = false) -> void:
	var e: InputEvent
	if drag:
		e = InputEventScreenDrag.new()
		e.relative = Vector2.ZERO
	else:
		e = InputEventScreenTouch.new()
		e.pressed = pressed
	e.index = idx
	e.position = pos
	Input.parse_input_event(e)


func _screen() -> Vector2:
	return get_viewport().get_visible_rect().size


func _stick_home() -> Vector2:
	return Vector2(190.0, _screen().y - 170.0)


func _attack_center() -> Vector2:
	var s := _screen()
	return Vector2(s.x - 160.0, s.y - 150.0)


func _skill_center() -> Vector2:
	var s := _screen()
	return Vector2(s.x - 330.0, s.y - 95.0)


func _cancel_center() -> Vector2:
	var s := _screen()
	return Vector2(s.x - 330.0, s.y - 300.0)


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		if not active:
			active = true
			canvas.visible = true
		in_use = true
		var p: Vector2 = event.position
		if event.pressed:
			for c in pass_through:
				if is_instance_valid(c) and c.is_visible_in_tree() and c.get_global_rect().has_point(p):
					return
			var s := _screen()
			if p.distance_to(_attack_center()) < 100.0 and _atk_idx == -1:
				_atk_idx = event.index
				_atk_origin = p
				attacking = true
				aim_vec = Vector2.ZERO
				_atk_press_t = 0.12
			elif p.distance_to(_skill_center()) < 78.0 and _skill_idx == -1:
				if cd_ratio > 0.0:
					_denied_t = 0.3
				else:
					_skill_idx = event.index
					_skill_origin = p
					skill_aiming = true
					skill_aim = Vector2.ZERO
					skill_cancel = false
					_skill_press_t = 0.12
			elif p.x < s.x * 0.5 and p.y > s.y * 0.3 and _move_idx == -1:
				_move_idx = event.index
				# Grab the stick where the thumb lands if it's far from the resting spot
				_move_origin = p if p.distance_to(_stick_home()) > STICK_R else _stick_home()
				_update_move(p)
		else:
			if event.index == _move_idx:
				_move_idx = -1
				move = Vector2.ZERO
				_move_knob = Vector2.ZERO
			elif event.index == _atk_idx:
				_atk_idx = -1
				attacking = false
				aim_vec = Vector2.ZERO
			elif event.index == _skill_idx:
				_skill_idx = -1
				if not skill_cancel:
					skill_dir = skill_aim if skill_aim.length() > 0.25 else Vector2.ZERO
					special_count += 1
				skill_aiming = false
				skill_cancel = false
				skill_aim = Vector2.ZERO
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var p: Vector2 = event.position
		if event.index == _move_idx:
			_update_move(p)
		elif event.index == _atk_idx:
			var v: Vector2 = p - _atk_origin
			aim_vec = (v.limit_length(AIM_R) / AIM_R) if v.length() > DEAD else Vector2.ZERO
		elif event.index == _skill_idx:
			var v: Vector2 = p - _skill_origin
			skill_aim = (v.limit_length(AIM_R) / AIM_R) if v.length() > DEAD else Vector2.ZERO
			skill_cancel = p.distance_to(_cancel_center()) < 62.0
		get_viewport().set_input_as_handled()


func _update_move(p: Vector2) -> void:
	_move_knob = (p - _move_origin).limit_length(STICK_R)
	move = _move_knob / STICK_R
	if move.length() < 0.15:
		move = Vector2.ZERO


func set_enabled(v: bool) -> void:
	enabled = v
	if not v:
		_move_idx = -1
		_atk_idx = -1
		_skill_idx = -1
		move = Vector2.ZERO
		aim_vec = Vector2.ZERO
		attacking = false
		skill_aiming = false
		skill_cancel = false
		_move_knob = Vector2.ZERO
	canvas.visible = active and v


func _process(delta: float) -> void:
	_atk_press_t = maxf(0.0, _atk_press_t - delta)
	_skill_press_t = maxf(0.0, _skill_press_t - delta)
	_denied_t = maxf(0.0, _denied_t - delta)
	if canvas.visible:
		canvas.queue_redraw()


# ------------------------------------------------------------------ drawing
func _draw_controls() -> void:
	var f := UI.bold_font()
	# Move stick
	var held := _move_idx != -1
	var mo := _move_origin if held else _stick_home()
	var bs := STICK_R * 2.3
	canvas.draw_texture_rect(tex_base, Rect2(mo - Vector2(bs, bs) / 2.0, Vector2(bs, bs)), false, Color(1, 1, 1, 0.85 if held else 0.4))
	var ks := 74.0
	canvas.draw_texture_rect(tex_knob, Rect2(mo + _move_knob - Vector2(ks, ks) / 2.0, Vector2(ks, ks)), false, Color(1, 1, 1, 0.95 if held else 0.5))

	# Attack button
	var ac := _attack_center()
	var ar := 66.0 * (0.92 if _atk_press_t > 0.0 else 1.0)
	canvas.draw_circle(ac, ar + 6.0, Color(0, 0, 0, 0.25))
	canvas.draw_circle(ac, ar, Color(GC.C_PANEL, 0.78 if attacking else 0.6))
	canvas.draw_arc(ac, ar, 0, TAU, 56, Color(accent, 0.95 if attacking else 0.6), 4.0, true)
	if attacking:
		canvas.draw_arc(ac, ar + 10.0, 0, TAU, 56, Color(accent, 0.25), 6.0, true)
	_draw_crosshair(ac, 26.0, Color(1, 1, 1, 0.9 if attacking else 0.7))
	if attacking and aim_vec.length() > 0.0:
		var kp := ac + aim_vec * (ar - 14.0)
		canvas.draw_circle(kp, 16.0, Color(accent, 0.9))
		canvas.draw_circle(kp, 7.0, Color.WHITE)
	canvas.draw_string(f, ac + Vector2(-60, ar + 26.0), "ATTACK", HORIZONTAL_ALIGNMENT_CENTER, 120, 15, Color(1, 1, 1, 0.55))

	# Skill button
	var sc := _skill_center()
	var sr := 50.0 * (0.9 if _skill_press_t > 0.0 else 1.0)
	if _denied_t > 0.0:
		sc.x += sin(_denied_t * 60.0) * 5.0
	var ready := cd_ratio <= 0.0
	canvas.draw_circle(sc, sr + 5.0, Color(0, 0, 0, 0.25))
	canvas.draw_texture_rect(tex_btn, Rect2(sc - Vector2(sr, sr) * 1.25, Vector2(sr, sr) * 2.5), false, Color(1, 1, 1, 1.0 if ready else 0.4))
	if not ready:
		var pts := PackedVector2Array([sc])
		for i in 33:
			pts.append(sc + Vector2.from_angle(-PI / 2.0 + TAU * cd_ratio * i / 32.0) * sr)
		canvas.draw_colored_polygon(pts, Color(0.04, 0.05, 0.13, 0.6))
		canvas.draw_string(UI.title_font(), sc + Vector2(-40, 10), "%d" % ceili(cd_left) if cd_left >= 1.0 else "%.1f" % cd_left,
			HORIZONTAL_ALIGNMENT_CENTER, 80, 26, Color.WHITE)
	else:
		var g := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0)
		canvas.draw_arc(sc, sr + 3.0, 0, TAU, 48, Color(accent, 0.35 + 0.35 * g), 3.0, true)
	if skill_aiming and skill_aim.length() > 0.0:
		var kp := sc + skill_aim * (sr - 8.0)
		canvas.draw_circle(kp, 13.0, Color(GC.C_RED if skill_cancel else accent, 0.95))
	canvas.draw_string(f, sc + Vector2(-80, sr + 24.0), skill_name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(1, 1, 1, 0.55))

	# Cancel target while aiming the skill
	if skill_aiming:
		var cc := _cancel_center()
		var cr := 40.0 * (1.15 if skill_cancel else 1.0)
		canvas.draw_circle(cc, cr, Color(GC.C_RED, 0.85 if skill_cancel else 0.35))
		canvas.draw_arc(cc, cr, 0, TAU, 40, Color(1, 1, 1, 0.7), 2.5, true)
		var d := cr * 0.38
		canvas.draw_line(cc + Vector2(-d, -d), cc + Vector2(d, d), Color.WHITE, 5.0, true)
		canvas.draw_line(cc + Vector2(-d, d), cc + Vector2(d, -d), Color.WHITE, 5.0, true)
		canvas.draw_string(f, cc + Vector2(-60, cr + 22.0), "CANCEL", HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(1, 1, 1, 0.7))


func _draw_crosshair(c: Vector2, r: float, col: Color) -> void:
	canvas.draw_arc(c, r * 0.62, 0, TAU, 32, col, 3.0, true)
	for i in 4:
		var d := Vector2.from_angle(i * PI / 2.0)
		canvas.draw_line(c + d * r * 0.35, c + d * r, col, 3.0, true)
	canvas.draw_circle(c, 3.5, col)
