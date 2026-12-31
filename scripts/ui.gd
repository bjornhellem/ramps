class_name Ui
extends RefCounted
## The look of the menus: a rally poster. Slanted boards, thick letters, orange and cream on dark pine.
const HOT := Color(1, 0.45, 0.1)
const PALE := Color(0.98, 0.94, 0.84)
const SOFT := Color(0.72, 0.8, 0.77)
const DARK := Color(0.045, 0.085, 0.095)
const PINE := Color(0.085, 0.15, 0.16)
const GOLD := Color(1, 0.78, 0.25)
static var made := {}

static func bold() -> Font:
	if not made.has("bold"):
		var f := FontVariation.new()
		f.base_font = ThemeDB.fallback_font
		f.variation_embolden = 1.1
		f.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
		f.spacing_glyph = 1
		made.bold = f
	return made.bold

static func semi() -> Font:
	if not made.has("semi"):
		var f := FontVariation.new()
		f.base_font = ThemeDB.fallback_font
		f.variation_embolden = 0.45
		made.semi = f
	return made.semi

static func board(c: Color, edge := Color(0, 0, 0, 0), slant := 0.14, left := 0, pad := Vector2(20, 9)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.skew = Vector2(slant, 0)
	s.set_corner_radius_all(5)
	s.border_color = edge
	if left: s.border_width_left = left
	elif edge.a > 0: s.set_border_width_all(2)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	s.anti_aliasing_size = 0.8
	return s

static func theme() -> Theme:
	if made.has("theme"): return made.theme
	var t := Theme.new()
	t.default_font = semi()
	t.set_stylebox("normal", "Button", board(Color(PINE, 0.92), HOT.darkened(0.35), 0.14, 5))
	t.set_stylebox("hover", "Button", board(Color(0.14, 0.25, 0.25, 0.96), HOT, 0.14, 9))
	t.set_stylebox("pressed", "Button", board(HOT, PALE, 0.14, 9))
	t.set_stylebox("hover_pressed", "Button", board(HOT.lightened(0.12), PALE, 0.14, 9))
	t.set_stylebox("disabled", "Button", board(Color(PINE, 0.5), Color(0.3, 0.35, 0.35), 0.14, 5))
	var ring := board(Color(0, 0, 0, 0), PALE)
	ring.draw_center = false
	ring.set_border_width_all(3)
	ring.set_expand_margin_all(3)
	t.set_stylebox("focus", "Button", ring)
	t.set_stylebox("focus", "CheckButton", ring)
	for c in ["normal", "hover", "pressed", "hover_pressed"]: t.set_stylebox(c, "CheckButton", StyleBoxEmpty.new())
	t.set_font("font", "Button", bold())
	t.set_font("font", "CheckButton", semi())
	t.set_color("font_color", "Button", PALE)
	for c in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]: t.set_color(c, "CheckButton", PALE)
	for c in ["font_hover_color", "font_focus_color"]: t.set_color(c, "Button", Color.WHITE)
	for c in ["font_pressed_color", "font_hover_pressed_color"]: t.set_color(c, "Button", DARK)
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.56, 0.55))
	t.set_stylebox("normal", "LineEdit", board(DARK, HOT.darkened(0.4), 0.0))
	t.set_stylebox("focus", "LineEdit", board(DARK, HOT, 0.0))
	t.set_stylebox("panel", "PanelContainer", board(Color(DARK, 0.88), Color(0, 0, 0, 0), 0.0, 0, Vector2(30, 24)))
	var groove := StyleBoxFlat.new()
	groove.bg_color = Color(0.02, 0.04, 0.045)
	groove.set_corner_radius_all(4)
	groove.content_margin_top = 5
	groove.content_margin_bottom = 5
	var full: StyleBoxFlat = groove.duplicate()
	full.bg_color = HOT
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", full)
	t.set_stylebox("grabber_area_highlight", "HSlider", full)
	t.set_stylebox("background", "ProgressBar", groove)
	t.set_stylebox("fill", "ProgressBar", full)
	made.theme = t
	return t

static func shade(from: Vector2, to: Vector2, dark: float) -> TextureRect:
	var g := Gradient.new()
	g.colors = [Color(0.02, 0.05, 0.06, dark), Color(0.02, 0.05, 0.06, 0)]
	var x := GradientTexture2D.new()
	x.gradient = g
	x.fill_from = from
	x.fill_to = to
	var r := TextureRect.new()
	r.texture = x
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
