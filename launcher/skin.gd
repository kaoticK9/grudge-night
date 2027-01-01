extends RefCounted
## The launcher's look: slate, quiet type, and the covers bring the colour. Same helpers as ui/kit.gd.
const INK := Color("10161f")
const INK2 := Color("1a2330")
const CREAM := Color("f1f5fa")
const RED := Color("18a65c")
const YELLOW := Color("5b9bff")
const RAISE := Color("28354a") # buttons and raised things
const GOLD := Color("ffc857")
const DIM := Color("93a3b8")
const SEATS := [Color("f0442e"), Color("3d8bff"), Color("ffc21a"), Color("27c281")]
static var _head: Font
static var _body: Font
static var _bold: Font

static func head() -> Font:
	if _head == null:
		var v := FontVariation.new(); v.base_font = load("res://ui/fonts/archivo.woff2"); v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}; _head = v
	return _head
static func body(bold := false) -> Font:
	if _body == null:
		var f: Font = load("res://ui/fonts/archivo.woff2")
		var a := FontVariation.new(); a.base_font = f; a.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 500}
		var b := FontVariation.new(); b.base_font = f; b.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 750}
		_body = a; _bold = b
	return _bold if bold else _body

static func box(bg: Color, radius := 10, pad := 16, border := Color.TRANSPARENT, bw := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg; s.set_corner_radius_all(radius); s.set_content_margin_all(pad)
	s.border_color = border; s.set_border_width_all(bw); s.anti_aliasing = true
	return s

static func label(text: String, size := 20, color := CREAM, heading := false, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", head() if heading else body(bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func wrap(l: Label, width := 0.0) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if width > 0: l.custom_minimum_size.x = width
	return l

static func outline(l: Label, px := 8, c := INK) -> Label:
	l.add_theme_constant_override("outline_size", px); l.add_theme_color_override("font_outline_color", c)
	return l

static func button(text: String, on_press: Callable, main := false, size := 20) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", head() if main else body(true))
	b.add_theme_font_size_override("font_size", size)
	var bg := RED if main else Color("28354a")
	var fg := CREAM
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var s := box(bg, 8, 12)
		s.content_margin_left = 22; s.content_margin_right = 22
		match st:
			"hover": s.bg_color = bg.lightened(0.12)
			"pressed": s.bg_color = bg.darkened(0.15)
			"disabled": s.bg_color = Color("1c2635")
			"focus": s.bg_color = Color.TRANSPARENT; s.border_color = YELLOW; s.set_border_width_all(3)
		b.add_theme_stylebox_override(st, s)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(c, fg)
	b.add_theme_color_override("font_disabled_color", Color("66758a"))
	b.pressed.connect(func(): Sfx.play("click"); on_press.call())
	b.mouse_entered.connect(func(): if not b.disabled: Sfx.play("hover"))
	return b

static func field(hint: String, text := "", max_len := 0) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint; e.text = text; e.max_length = max_len
	e.add_theme_font_override("font", body(true)); e.add_theme_font_size_override("font_size", 22)
	e.add_theme_color_override("font_color", CREAM); e.add_theme_color_override("caret_color", CREAM)
	e.add_theme_color_override("font_placeholder_color", Color("6d7d92"))
	e.add_theme_stylebox_override("normal", box(Color("0b1018"), 8, 12, RAISE, 2)); e.add_theme_stylebox_override("focus", box(Color("0b1018"), 8, 12, YELLOW, 2))
	return e

static func panel(style: StyleBox) -> PanelContainer:
	var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", style); return p
static func col(gap := 12) -> VBoxContainer:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", gap); return v
static func row(gap := 12) -> HBoxContainer:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", gap); return h
static func grow(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return c
static func fill(c: Control, margin := 0) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, margin); return c
