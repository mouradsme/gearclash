class_name UI
extends RefCounted
## Shared UI styling: fonts, theme and small widget helpers.

static var _theme: Theme
static var _title_font: Font
static var _body_font: Font
static var _bold_font: Font


static func title_font() -> Font:
	if _title_font == null:
		_title_font = load("res://assets/fonts/RussoOne-Regular.ttf")
	return _title_font


static func body_font() -> Font:
	if _body_font == null:
		var fv := FontVariation.new()
		fv.base_font = load("res://assets/fonts/Rubik-Variable.ttf")
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 500}
		_body_font = fv
	return _body_font


static func bold_font() -> Font:
	if _bold_font == null:
		var fv := FontVariation.new()
		fv.base_font = load("res://assets/fonts/Rubik-Variable.ttf")
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
		_bold_font = fv
	return _bold_font


static func box(bg: Color, border: Color = Color.TRANSPARENT, radius: int = 14, bw: int = 2, bottom: int = -1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	if bottom >= 0:
		s.border_width_bottom = bottom
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func panel_box(alpha: float = 0.92) -> StyleBoxFlat:
	var s := box(Color(GC.C_PANEL, alpha), GC.C_LINE, 18, 2)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 14
	s.shadow_offset = Vector2(0, 6)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 18
	s.content_margin_bottom = 18
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 20
	t.set_color("font_color", "Label", GC.C_TEXT)
	t.set_stylebox("panel", "PanelContainer", panel_box())
	# Buttons: chunky with a darker bottom lip
	t.set_stylebox("normal", "Button", box(GC.C_PANEL_HI, Color("1a1f45"), 12, 2, 5))
	t.set_stylebox("hover", "Button", box(Color("37417f"), Color("1a1f45"), 12, 2, 5))
	t.set_stylebox("pressed", "Button", box(Color("232955"), Color("1a1f45"), 12, 2, 2))
	t.set_stylebox("disabled", "Button", box(Color(GC.C_PANEL_HI, 0.45), Color(0, 0, 0, 0.2), 12, 2, 5))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, GC.C_GOLD, 12, 2))
	t.set_font("font", "Button", bold_font())
	t.set_font_size("font_size", "Button", 20)
	t.set_color("font_color", "Button", GC.C_TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", GC.C_GOLD)
	t.set_color("font_disabled_color", "Button", Color(GC.C_MUTED, 0.5))
	# Line edits
	t.set_stylebox("normal", "LineEdit", box(Color("12152e"), GC.C_LINE, 10, 2))
	t.set_stylebox("focus", "LineEdit", box(Color("12152e"), GC.C_GOLD, 10, 2))
	t.set_font("font", "LineEdit", bold_font())
	t.set_font_size("font_size", "LineEdit", 20)
	t.set_color("font_color", "LineEdit", GC.C_TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(GC.C_MUTED, 0.6))
	t.set_color("caret_color", "LineEdit", GC.C_GOLD)
	_theme = t
	return t


## Primary call-to-action button (gold).
static func accent(b: Button, col: Color = GC.C_GOLD) -> Button:
	b.add_theme_stylebox_override("normal", box(col, col.darkened(0.45), 12, 2, 5))
	b.add_theme_stylebox_override("hover", box(col.lightened(0.15), col.darkened(0.45), 12, 2, 5))
	b.add_theme_stylebox_override("pressed", box(col.darkened(0.1), col.darkened(0.45), 12, 2, 2))
	b.add_theme_color_override("font_color", GC.C_INK)
	b.add_theme_color_override("font_hover_color", GC.C_INK)
	b.add_theme_color_override("font_pressed_color", GC.C_INK)
	b.add_theme_color_override("font_focus_color", GC.C_INK)
	return b


static func label(text: String, size: int = 20, col: Color = GC.C_TEXT, font: Font = null, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if font:
		l.add_theme_font_override("font", font)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", GC.C_INK)
	return l


static func button(text: String, cb: Callable, min_w: int = 0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 52)
	b.pressed.connect(func(): Sfx.play("click"); cb.call())
	return b
