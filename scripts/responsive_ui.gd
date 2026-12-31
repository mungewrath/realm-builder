extends RefCounted

const TARGET := 48
const MOBILE_DENSITY := 0.5
const MOBILE_TARGET := int(TARGET * MOBILE_DENSITY)


static func compact(view: Vector2) -> bool:
	return view.x < 1024 or view.y < 540


# Web canvas backing pixels include DPR. Scale once at the root so layout,
# drawing and input all use the same CSS-sized coordinate system.
static func sync_web_scale(window: Window) -> void:
	var dpr := maxf(1.0, DisplayServer.screen_get_scale())
	if not is_equal_approx(window.content_scale_factor, dpr):
		window.content_scale_factor = dpr


static func surface(color: Color, padding: int = 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


static func button_theme(density: float = 1.0) -> Theme:
	var theme := Theme.new()
	var states := {
		"normal": Color("27343d"), "hover": Color("364957"),
		"pressed": Color("70532e"), "hover_pressed": Color("805d33"),
		"disabled": Color("20272e"),
	}
	for state in states:
		var style := surface(states[state], roundi(8 * density))
		style.set_border_width_all(1)
		style.border_color = Color("53616b") if state != "disabled" else Color("343e46")
		theme.set_stylebox(state, "Button", style)
	theme.set_color("font_disabled_color", "Button", Color("a5adb4"))
	return theme


# Preserve authored sizes so rotating back to a wide layout restores them
# rather than scaling rounded values again.
static func scale_controls(node: Node, density: float) -> void:
	var fonts: Array[StringName] = []
	if node is RichTextLabel:
		fonts = [&"normal_font_size", &"bold_font_size", &"italics_font_size",
			&"bold_italics_font_size", &"mono_font_size"]
	elif node is Label or node is Button or node is TextEdit:
		fonts = [&"font_size"]
	if not fonts.is_empty():
		var control := node as Control
		if density < 1.0 or control.has_meta(&"base_ui_fonts"):
			var base: Dictionary = control.get_meta(&"base_ui_fonts", {})
			for font in fonts:
				if not base.has(font):
					base[font] = control.get_theme_font_size(font) * (1 if control.has_theme_font_size_override(font) else -1)
				if density == 1.0 and base[font] < 0:
					control.remove_theme_font_size_override(font)
				else:
					control.add_theme_font_size_override(font, roundi(absi(base[font]) * density))
			control.set_meta(&"base_ui_fonts", base)
	if node is Button and (density < 1.0 or node.has_meta(&"base_ui_minimum")):
		var minimum: Vector2 = node.get_meta(&"base_ui_minimum", node.custom_minimum_size)
		node.set_meta(&"base_ui_minimum", minimum)
		node.custom_minimum_size = (minimum * density).round()
	for child in node.get_children():
		scale_controls(child, density)


static func scroll_body() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.scroll_deadzone = 10
	scroll.follow_focus = true
	return scroll
