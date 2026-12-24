class_name UiStyle
extends RefCounted
## Gemeinsames Aussehen aller Bedienelemente über der 3D-Szene: Holz, Gold und die Schriften der Buchseiten.

const GOLD: Color = Color(0.93, 0.78, 0.47)
const CREAM: Color = Color(0.95, 0.88, 0.74)
const WOOD: Color = Color(0.11, 0.065, 0.04, 0.93)


static func label(font: Font, size: int, color: Color) -> Label:
	var out: Label = Label.new()
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_font_override("font", font)
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	out.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	out.add_theme_constant_override("shadow_offset_y", 3)
	return out


static func button(text: String, size: int) -> Button:
	var out: Button = Button.new()
	out.text = text
	out.focus_mode = Control.FOCUS_NONE
	out.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	out.add_theme_font_size_override("font_size", size)
	return out


static func box(color: Color, border: Color, margin: float) -> StyleBoxFlat:
	var out: StyleBoxFlat = StyleBoxFlat.new()
	out.bg_color = color
	out.border_color = border
	out.set_border_width_all(2)
	out.set_corner_radius_all(6)
	out.set_content_margin_all(margin)
	return out


static func make_theme() -> Theme:
	var out: Theme = Theme.new()
	out.default_font = PageStyle.BODY
	out.set_stylebox("panel", "PanelContainer", box(WOOD, Color(GOLD, 0.55), 18))
	out.set_stylebox("normal", "Button", box(Color(0.22, 0.13, 0.07), Color(GOLD, 0.4), 9))
	out.set_stylebox("hover", "Button", box(Color(0.36, 0.2, 0.09), GOLD, 9))
	out.set_stylebox("pressed", "Button", box(Color(0.16, 0.09, 0.05), GOLD, 9))
	out.set_color("font_color", "Button", CREAM)
	out.set_color("font_hover_color", "Button", Color.WHITE)
	out.set_color("font_pressed_color", "Button", GOLD)
	out.set_stylebox("slider", "HSlider", box(Color(0.05, 0.03, 0.02), Color(GOLD, 0.4), 3))
	out.set_stylebox("grabber_area", "HSlider", box(Color(0.7, 0.47, 0.18), GOLD, 3))
	out.set_stylebox("grabber_area_highlight", "HSlider", box(Color(0.85, 0.6, 0.25), GOLD, 3))
	return out
