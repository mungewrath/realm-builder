extends PanelContainer

# Pre-game / in-game tuning screen, built from scripts/game_settings.gd.
#
# Layout is master-detail: an index of sections on the left (wide screens)
# or as a first page (narrow/phone screens), the selected section's rows as
# a page with a Back button, and a Share page for export/import/reset. On
# narrow screens rows stack vertically with full-width controls.
#
# On touch, numeric rows open a dedicated editor with a large slider for
# suitable ranges and a keypad for exact entry. This keeps sliders out of
# the scrolling list. Desktop keeps inline sliders and spin boxes.
# Changes are emitted immediately so main.gd can apply them live and
# persist them; structural ("restart") values are stored right away and
# take effect on the next realm start. All glyphs are plain ASCII so they
# render on every platform font.

signal start_requested
signal restart_requested
signal load_requested
signal save_requested
signal changed(key, value)
signal changed_all

const UI := preload("res://scripts/responsive_ui.gd")
const TITLES := {
	"start": "Game Start & World",
	"economy": "Economy, Buildings & Costs",
	"halls": "Halls & Production",
	"heroes": "Heroes",
	"combat": "Combat & Units",
	"weather": "Wildlife, Dens & Ecology",
	"factions": "Factions, Plague & the Unquiet",
	"vision": "Vision & Fog",
}

var settings = null
var in_game := false

var _rows := {}
var _bodies := {}
var _status: Label
var _status_text := ""
var _start_button: Button
var _restart_button: Button
var _load_button: Button
var _save_button: Button
var _has_save := false
var _import_edit: TextEdit
var _syncing := false
var _built := false

var _page := "index" # index | detail | share
var _section := "start"
var _compact := false
var _touch := false
var _wide_editor := true
# -1 = auto (from viewport), 0 = wide, 1 = compact (also touch). Tests use this.
var _force_compact := -1
var _index_pane: Control
var _detail_pane: Control
var _share_pane: Control
var _detail_title: Label
var _back_button: Button
var _next_button: Button
var _index_buttons := {}
var _detail_scroll: ScrollContainer
var _realm_actions: BoxContainer
var _page_host: Control

# In-app numeric editor dialog (touch mode).
var _editor_layer: Control
var _editor_title: Label
var _editor_hint: Label
var _editor_display: Label
var _editor_error: Label
var _editor_slider: HSlider
var _editor_card: PanelContainer
var _editor_scroll: ScrollContainer
var _editor_key := ""
var _editor_text := ""


func _ready() -> void:
	_connect_viewport()


func setup(p_settings, p_in_game: bool) -> void:
	settings = p_settings
	in_game = p_in_game
	_connect_viewport()
	if not _built:
		_read_layout()
		theme = UI.button_theme()
		_build()
		_built = true
	_apply_mode()
	refresh_values()


func _connect_viewport() -> void:
	if not is_inside_tree():
		return
	var vp = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_maybe_relayout):
		vp.size_changed.connect(_maybe_relayout, CONNECT_DEFERRED)


func set_in_game(on: bool) -> void:
	in_game = on
	if _built:
		_apply_mode()


func set_has_save(has_save: bool) -> void:
	_has_save = has_save
	if _built:
		_apply_mode()


func set_status(msg: String) -> void:
	_status_text = msg
	if _status != null:
		_status.text = msg
		_status.visible = not msg.is_empty()


# --- Responsive metrics ---------------------------------------------------------

func _viewport_size() -> Vector2:
	if is_inside_tree():
		return get_viewport_rect().size
	return Vector2(1280, 720)


func _is_touch_display() -> bool:
	if DisplayServer.is_touchscreen_available():
		return true
	for tag in ["web_ios", "web_android", "android", "ios"]:
		if OS.has_feature(tag):
			return true
	return false


func _read_layout() -> void:
	var vp := _viewport_size()
	_compact = UI.compact(vp) if _force_compact == -1 else _force_compact == 1
	# Narrow pointer windows get the same controls, including in emulators
	# that do not report a touchscreen to Godot.
	_touch = (_compact or _is_touch_display()) if _force_compact == -1 else _compact
	_wide_editor = vp.x >= 550


func _maybe_relayout() -> void:
	if not _built or settings == null:
		return
	var before := [_compact, _touch, _wide_editor]
	_read_layout()
	if before != [_compact, _touch, _wide_editor]:
		rebuild_screen()
	else:
		_layout_editor()


func rebuild_screen() -> void:
	if settings == null:
		return
	_read_layout()
	var draft := _editor_text
	var editing := _editor_key
	var import_text := _import_edit.text if is_instance_valid(_import_edit) else ""
	var detail_offset := _detail_scroll.scroll_vertical if is_instance_valid(_detail_scroll) else 0
	_editor_key = ""
	_editor_text = ""
	for c in get_children():
		remove_child(c)
		c.free()
	_rows.clear()
	_bodies.clear()
	_index_buttons.clear()
	_build()
	refresh_values()
	_apply_mode()
	_apply_page_visibility()
	_import_edit.text = import_text
	_detail_scroll.set_deferred("scroll_vertical", detail_offset)
	if not editing.is_empty():
		_open_editor(editing)
		_editor_text = draft
		_editor_update_display()


# --- Navigation -----------------------------------------------------------------

func show_section(section: String) -> void:
	if settings == null or not settings.sections.has(section):
		return
	if section != _section or _page != "detail":
		_detail_scroll.scroll_vertical = 0
	_section = section
	_page = "detail"
	_apply_page_visibility()


func show_index() -> void:
	_page = "index"
	_apply_page_visibility()


func show_share() -> void:
	_page = "share"
	_apply_page_visibility()


func _apply_page_visibility() -> void:
	if _index_pane == null:
		return
	_index_pane.visible = not _compact or _page == "index"
	_detail_pane.visible = _page == "detail" or (not _compact and _page != "share")
	_share_pane.visible = _page == "share"
	if _back_button != null:
		_back_button.visible = _compact
	if _detail_title != null:
		_detail_title.text = String(TITLES.get(_section, _section))
	for section in _bodies:
		(_bodies[section] as Control).visible = section == _section
	if _next_button != null:
		var idx: int = settings.sections.find(_section)
		if idx >= 0 and idx + 1 < settings.sections.size():
			_next_button.text = "Next: %s >" % String(TITLES.get(settings.sections[idx + 1], ""))
		else:
			_next_button.text = "Next: Share & Reset >"
	for section in _index_buttons:
		var b: Button = _index_buttons[section]
		b.set_pressed_no_signal(section == _section and _detail_pane.visible)


func _apply_mode() -> void:
	if _start_button != null:
		_start_button.text = "Close" if in_game else "Back to Menu"
	if _restart_button != null:
		_restart_button.visible = in_game
		_realm_actions.visible = in_game
	if _load_button != null:
		_load_button.visible = _has_save and in_game and not _compact
		_load_button.disabled = not _has_save
	if _save_button != null:
		_save_button.visible = in_game and not _compact


# --- Building the pages -----------------------------------------------------------

func _build() -> void:
	add_theme_stylebox_override("panel", UI.surface(Color("151e25")))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(vb)

	# Header: title plus the primary actions, always reachable on any page.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = "Settings" if _compact else "Realm Settings"
	title.add_theme_font_size_override("font_size", 25 if _compact else 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_realm_actions = HBoxContainer.new()
	_realm_actions.add_theme_constant_override("separation", 6)
	_restart_button = _make_button("Restart", 48)
	_restart_button.tooltip_text = "Reload with the current settings (world and start values apply)."
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_realm_actions.add_child(_restart_button)
	_save_button = _make_button("Save", 48)
	_save_button.tooltip_text = "Write the current realm to the save slot."
	_save_button.pressed.connect(func() -> void: save_requested.emit())
	_realm_actions.add_child(_save_button)
	_load_button = _make_button("Load", 48)
	_load_button.tooltip_text = "Resume the saved realm using the current settings."
	_load_button.pressed.connect(func() -> void: load_requested.emit())
	_realm_actions.add_child(_load_button)
	_start_button = _make_button("Back to Menu", 48)
	_start_button.pressed.connect(func() -> void: start_requested.emit())
	head.add_child(_start_button)
	vb.add_child(head)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.max_lines_visible = 2
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.add_theme_font_size_override("font_size", 16)
	_status.add_theme_color_override("font_color", Color(0.75, 0.82, 0.7))
	set_status(_status_text)
	vb.add_child(_status)

	var host := HBoxContainer.new()
	host.add_theme_constant_override("separation", 12)
	host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(host)
	_page_host = vb

	_index_pane = _build_index_pane()
	host.add_child(_index_pane)
	_detail_pane = _build_detail_pane()
	host.add_child(_detail_pane)
	_share_pane = _build_share_pane()
	host.add_child(_share_pane)

	_build_editor_layer()
	add_child(_editor_layer)
	var density := UI.MOBILE_DENSITY if _compact else 1.0
	theme = UI.button_theme(density)
	if _compact:
		UI.scale_controls(self, density)
	_layout_editor()
	_built = true
	_apply_page_visibility()


func _build_index_pane() -> Control:
	var pane := VBoxContainer.new()
	pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := UI.scroll_body()
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	pane.add_child(scroll)
	var intro := Label.new()
	intro.text = "Changes save automatically. Values marked (restart) apply to the next realm. An asterisk marks a change."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 16)
	list.add_child(intro)
	list.add_child(_realm_actions)
	for section in settings.sections:
		var keys: Array = settings.section_keys(section)
		var modified := false
		for k in keys:
			if settings.is_user_modified(k):
				modified = true
				break
		var b := _make_button(_index_text(section, keys.size(), modified), 54)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(show_section.bind(section))
		list.add_child(b)
		_index_buttons[section] = b
	var share_btn := _make_button("Share, Export & Reset...", 54)
	share_btn.tooltip_text = "Export/import a settings file and reset tweaks."
	share_btn.pressed.connect(show_share)
	list.add_child(share_btn)
	if not _compact:
		pane.custom_minimum_size.x = 290
		pane.size_flags_horizontal = Control.SIZE_FILL
	return pane


func _index_text(section: String, count: int, modified: bool) -> String:
	return "%s  (%d)%s" % [String(TITLES.get(section, section)), count,
		"  *" if modified else ""]


func _build_detail_pane() -> Control:
	var pane := VBoxContainer.new()
	pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_back_button = _make_button("< Sections", 48)
	_back_button.pressed.connect(show_index)
	head.add_child(_back_button)
	_detail_title = Label.new()
	_detail_title.add_theme_font_size_override("font_size", 22)
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not _compact:
		head.add_child(_detail_title)
	var reset := _make_button("Reset section", 48)
	reset.tooltip_text = "Reset this section to shipped defaults."
	reset.add_theme_font_size_override("font_size", 16)
	reset.pressed.connect(func() -> void: _on_reset_section(_section))
	head.add_child(reset)
	pane.add_child(head)

	var scroll := UI.scroll_body()
	_detail_scroll = scroll
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	if _compact:
		list.add_child(_detail_title)
	scroll.add_child(list)
	pane.add_child(scroll)
	for section in settings.sections:
		_build_section(list, section)
	_next_button = _make_button("Next >", 52)
	_next_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_next_button.pressed.connect(_on_next)
	list.add_child(_next_button)
	return pane


func _on_next() -> void:
	var idx: int = settings.sections.find(_section)
	if idx >= 0 and idx + 1 < settings.sections.size():
		show_section(settings.sections[idx + 1])
	else:
		show_share()


func _build_share_pane() -> Control:
	var pane := VBoxContainer.new()
	pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var back := _make_button("< Sections", 48)
	back.pressed.connect(show_index)
	back.visible = _compact
	head.add_child(back)
	var heading := Label.new()
	heading.text = "Share, Export & Reset"
	heading.add_theme_font_size_override("font_size", 22)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(heading)
	pane.add_child(head)

	var scroll := UI.scroll_body()
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	pane.add_child(scroll)

	var desc := Label.new()
	desc.text = ("Export writes the current values as a game_settings.cfg file. "
		+ "On desktop it lands in settings/ in the project (commit it); in the "
		+ "web build it downloads the file - save it as settings/game_settings.cfg "
		+ "in source control and re-export to ship those values as defaults.")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 16)
	body.add_child(desc)
	var export_btn := _make_button("Export settings file", 52)
	export_btn.pressed.connect(_on_export)
	body.add_child(export_btn)
	_import_edit = TextEdit.new()
	_import_edit.placeholder_text = "Exported settings appear here - or paste a game_settings.cfg to import it."
	_import_edit.custom_minimum_size.y = 100
	_import_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_import_edit.add_theme_font_size_override("font_size", 16)
	body.add_child(_import_edit)
	var import_btn := _make_button("Import pasted settings", 52)
	import_btn.pressed.connect(_on_import)
	body.add_child(import_btn)
	var reset_btn := _make_button("Reset to shipped defaults", 52)
	reset_btn.tooltip_text = "Forget your saved tweaks; shipped/code defaults apply again."
	reset_btn.pressed.connect(_on_reset_all)
	body.add_child(reset_btn)
	var factory_btn := _make_button("Factory defaults", 52)
	factory_btn.tooltip_text = "Force the values written in the game code, ignoring the shipped file."
	factory_btn.pressed.connect(_on_factory)
	body.add_child(factory_btn)
	return pane


func _build_section(list: VBoxContainer, section: String) -> void:
	var keys: Array = settings.section_keys(section)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.visible = section == _section
	list.add_child(body)
	_bodies[section] = body
	for key in keys:
		body.add_child(_build_row(key))


func _make_button(text: String, base_height: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(UI.TARGET, base_height)
	b.add_theme_font_size_override("font_size", 17)
	return b


func _build_row(key: String) -> Control:
	var e: Dictionary = settings.entry(key)
	var scope_note := "  (restart)" if String(e.scope) == "restart" else ""
	var label := Label.new()
	label.text = String(e.label) + scope_note
	label.add_theme_font_size_override("font_size", 17)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _compact:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		label.custom_minimum_size.x = 190
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hint_text := String(e.get("hint", ""))
	label.tooltip_text = ("%s\nDefault: %s" % [hint_text, str(e.default)]) \
		if hint_text != "" else "Default: %s" % str(e.default)

	var rec := {"label": label, "key": key,
		"base_label": String(e.label) + scope_note}
	var ctrl_row: Control
	var root: Control
	if _compact:
		var root_box := VBoxContainer.new()
		root_box.add_theme_constant_override("separation", 4)
		root_box.add_child(label)
		var inner := HBoxContainer.new()
		inner.add_theme_constant_override("separation", 8)
		root_box.add_child(inner)
		root = root_box
		ctrl_row = inner
	else:
		var root_box := HBoxContainer.new()
		root_box.add_theme_constant_override("separation", 8)
		root_box.add_child(label)
		root = root_box
		ctrl_row = root_box
	rec["row"] = root

	if String(e.kind) == "bool":
		if _touch:
			var toggle := _make_button("", 52)
			toggle.toggle_mode = true
			toggle.text = "On" if bool(settings.values.get(key, e.default)) else "Off"
			toggle.custom_minimum_size.x = 110
			if _compact:
				toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			toggle.toggled.connect(_on_check.bind(key))
			ctrl_row.add_child(toggle)
			rec["check"] = toggle
			rec["toggle"] = true
		else:
			var chk := CheckBox.new()
			chk.custom_minimum_size = Vector2(60, 48)
			chk.toggled.connect(_on_check.bind(key))
			ctrl_row.add_child(chk)
			rec["check"] = chk
	elif _touch:
		var value_btn := _make_button("", 52)
		value_btn.text = _format_number(e, float(settings.values.get(key, e.default)))
		value_btn.add_theme_font_size_override("font_size", 20)
		value_btn.custom_minimum_size.x = 134
		if _compact:
			value_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value_btn.tooltip_text = "Tap to enter a value."
		value_btn.pressed.connect(_open_editor.bind(key))
		ctrl_row.add_child(value_btn)
		rec["value_button"] = value_btn
	else:
		var lo: float = float(e.min)
		var hi: float = float(e.max)
		if _has_slider(e):
			var slider := HSlider.new()
			slider.min_value = lo
			slider.max_value = hi
			slider.step = float(e.step)
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slider.custom_minimum_size = Vector2(100, 48)
			slider.value_changed.connect(_on_slider.bind(key))
			ctrl_row.add_child(slider)
			rec["slider"] = slider
		var spin := SpinBox.new()
		spin.min_value = lo
		spin.max_value = hi
		spin.step = float(e.step)
		spin.custom_minimum_size = Vector2(124, 48)
		spin.add_theme_font_size_override("font_size", 18)
		var le := spin.get_line_edit()
		if le != null:
			le.add_theme_font_size_override("font_size", 18)
			le.custom_minimum_size.x = 72
		spin.value_changed.connect(_on_spin.bind(key))
		ctrl_row.add_child(spin)
		rec["spin"] = spin
	_rows[key] = rec
	return root


# --- In-app numeric keypad dialog -------------------------------------------------

func _has_slider(e: Dictionary) -> bool:
	return (float(e.max) - float(e.min)) / maxf(float(e.step), 0.0001) <= 2000.0

func _build_editor_layer() -> void:
	_editor_layer = Control.new()
	_editor_layer.name = "ValueEditor"
	_editor_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_editor_layer.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_editor_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_editor_layer.add_child(center)

	_editor_card = PanelContainer.new()
	_editor_card.add_theme_stylebox_override("panel", UI.surface(Color("202c35")))
	center.add_child(_editor_card)
	_editor_scroll = UI.scroll_body()
	_editor_card.add_child(_editor_scroll)

	var cols: BoxContainer
	if _wide_editor:
		cols = HBoxContainer.new()
	else:
		cols = VBoxContainer.new()
	cols.add_theme_constant_override("separation", 8)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_scroll.add_child(cols)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 6)
	cols.add_child(info)

	_editor_title = Label.new()
	_editor_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_editor_title.add_theme_font_size_override("font_size", 20)
	info.add_child(_editor_title)

	_editor_hint = Label.new()
	_editor_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_editor_hint.add_theme_font_size_override("font_size", 16)
	_editor_hint.add_theme_color_override("font_color", Color(0.72, 0.76, 0.82))
	info.add_child(_editor_hint)

	_editor_display = Label.new()
	_editor_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_editor_display.add_theme_font_size_override("font_size", 28)
	_editor_display.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_editor_display.add_theme_color_override("font_color", Color(0.98, 0.94, 0.78))
	_editor_display.custom_minimum_size.y = 38
	_editor_display.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(_editor_display)
	_editor_slider = HSlider.new()
	_editor_slider.custom_minimum_size = Vector2(160, UI.TARGET)
	var thumb := preload("res://scripts/slider_thumb.svg")
	_editor_slider.add_theme_icon_override("grabber", thumb)
	_editor_slider.add_theme_icon_override("grabber_highlight", thumb)
	var track := UI.surface(Color("546674"), 0)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	_editor_slider.add_theme_stylebox_override("slider", track)
	_editor_slider.add_theme_stylebox_override("grabber_area", UI.surface(Color("b8935e"), 0))
	_editor_slider.value_changed.connect(func(v: float) -> void:
		if _editor_key != "":
			_editor_text = _format_number(settings.entry(_editor_key), v)
			_editor_error.text = ""
			_editor_update_display())
	info.add_child(_editor_slider)

	_editor_error = Label.new()
	_editor_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_editor_error.add_theme_font_size_override("font_size", 16)
	_editor_error.add_theme_color_override("font_color", Color(0.95, 0.55, 0.5))
	_editor_error.text = ""
	info.add_child(_editor_error)

	var bh := UI.TARGET
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(grid)
	for ch in ["7", "8", "9"]:
		grid.add_child(_keypad_button(ch, _editor_press.bind(ch), bh))
	grid.add_child(_keypad_button("Del", _editor_backspace, bh))
	for ch in ["4", "5", "6"]:
		grid.add_child(_keypad_button(ch, _editor_press.bind(ch), bh))
	grid.add_child(_keypad_button("Clear", _editor_clear, bh))
	for ch in ["1", "2", "3"]:
		grid.add_child(_keypad_button(ch, _editor_press.bind(ch), bh))
	grid.add_child(_keypad_button("-", _editor_toggle_sign, bh))
	grid.add_child(_keypad_button(".", _editor_press.bind("."), bh))
	grid.add_child(_keypad_button("0", _editor_press.bind("0"), bh))
	grid.add_child(_keypad_button("-step", _editor_step.bind(-1.0), bh))
	grid.add_child(_keypad_button("+step", _editor_step.bind(1.0), bh))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cancel := _keypad_button("Cancel", _close_editor, bh)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(cancel)
	var apply := _keypad_button("Apply", _editor_apply, bh)
	apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(apply)
	if _wide_editor:
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		info.add_child(spacer)
		info.add_child(actions)
	else:
		cols.add_child(actions)


func _layout_editor() -> void:
	var view := _viewport_size()
	_editor_card.custom_minimum_size = Vector2(minf(view.x - 40, 640 if _wide_editor else 420),
		minf(view.y - 44, 315 if _wide_editor else 520))


func _keypad_button(text: String, cb: Callable, bh: int) -> Button:
	var b := _make_button(text, bh)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


func _format_number(e: Dictionary, v: float) -> String:
	if String(e.kind) == "int":
		return str(int(round(v)))
	var s := str(snappedf(v, 0.000001))
	if s.ends_with(".0"):
		s = s.substr(0, s.length() - 2)
	return s


func _open_editor(key: String) -> void:
	if settings == null or _editor_layer == null:
		return
	var e: Dictionary = settings.entry(key)
	if e.is_empty() or String(e.kind) == "bool":
		return
	_editor_key = key
	var v = settings.values.get(key, e.default)
	_editor_text = _format_number(e, float(v))
	_editor_title.text = String(e.label)
	var hint := String(e.get("hint", ""))
	var detail := "Min %s, max %s, step %s. Default %s." % [
		_format_number(e, float(e.min)), _format_number(e, float(e.max)),
		_format_number(e, float(e.step)), _format_number(e, float(e.default))]
	_editor_hint.text = (hint + "\n" + detail) if hint != "" else detail
	_editor_error.text = ""
	_editor_slider.visible = _has_slider(e)
	_editor_slider.set_block_signals(true)
	_editor_slider.min_value = float(e.min)
	_editor_slider.max_value = float(e.max)
	_editor_slider.step = float(e.step)
	_editor_slider.set_block_signals(false)
	_editor_update_display()
	_editor_scroll.scroll_vertical = 0
	_page_host.hide()
	_editor_layer.visible = true
	_editor_layer.move_to_front()


func _close_editor() -> void:
	_editor_key = ""
	_editor_text = ""
	if _editor_layer != null:
		_editor_layer.visible = false
		_page_host.show()


func _editor_update_display() -> void:
	if _editor_display != null:
		_editor_display.text = _editor_text if _editor_text != "" else "0"
		if _editor_text.is_valid_float():
			_editor_slider.set_value_no_signal(_editor_text.to_float())


func _editor_press(ch: String) -> void:
	if _editor_key == "":
		return
	var e: Dictionary = settings.entry(_editor_key)
	if ch == ".":
		if String(e.kind) == "int" or _editor_text.contains("."):
			return
		if _editor_text == "" or _editor_text == "-":
			_editor_text += "0"
		_editor_text += "."
	elif _editor_text == "0":
		_editor_text = ch
	else:
		_editor_text += ch
	_editor_error.text = ""
	_editor_update_display()


func _editor_toggle_sign() -> void:
	if _editor_key == "":
		return
	if _editor_text.begins_with("-"):
		_editor_text = _editor_text.substr(1)
	else:
		_editor_text = "-" + _editor_text
	_editor_error.text = ""
	_editor_update_display()


func _editor_backspace() -> void:
	if _editor_key == "":
		return
	if _editor_text != "":
		_editor_text = _editor_text.substr(0, _editor_text.length() - 1)
	_editor_error.text = ""
	_editor_update_display()


func _editor_clear() -> void:
	if _editor_key == "":
		return
	_editor_text = ""
	_editor_error.text = ""
	_editor_update_display()


func _editor_step(dir: float) -> void:
	if _editor_key == "":
		return
	var e: Dictionary = settings.entry(_editor_key)
	var cur: float
	if _editor_text.is_valid_float():
		cur = _editor_text.to_float()
	else:
		cur = float(settings.values.get(_editor_key, e.default))
	cur = clampf(cur + dir * float(e.step), float(e.min), float(e.max))
	_editor_text = _format_number(e, cur)
	_editor_error.text = ""
	_editor_update_display()


func _editor_apply() -> void:
	if _editor_key == "" or settings == null:
		return
	var txt := _editor_text.strip_edges()
	if txt == "" or txt == "-" or txt == "." or txt == "-.":
		_editor_error.text = "Enter a number first."
		return
	if not txt.is_valid_float():
		_editor_error.text = "Not a number: " + txt
		return
	var key := _editor_key
	_push(key, txt.to_float())
	_close_editor()


# --- Values ---------------------------------------------------------------------

func refresh_values() -> void:
	if settings == null:
		return
	_syncing = true
	for key in _rows:
		var rec: Dictionary = _rows[key]
		var e: Dictionary = settings.entry(key)
		var v = settings.values.get(key, e.default)
		if rec.has("check"):
			var cb := rec.check as BaseButton
			cb.set_pressed_no_signal(bool(v) if v is bool else false)
			if bool(rec.get("toggle", false)):
				(cb as Button).text = "On" if bool(v) else "Off"
		if rec.has("slider"):
			(rec.slider as HSlider).value = float(v)
		if rec.has("spin"):
			(rec.spin as SpinBox).value = float(v)
		if rec.has("value_button"):
			(rec.value_button as Button).text = _format_number(e, float(v))
		_mark_modified_label(rec)
	_syncing = false
	_refresh_index_markers()


func _refresh_index_markers() -> void:
	for section in _index_buttons:
		var keys: Array = settings.section_keys(section)
		var modified := false
		for k in keys:
			if settings.is_user_modified(k):
				modified = true
				break
		var b: Button = _index_buttons[section]
		b.text = _index_text(section, keys.size(), modified)


func _mark_modified_label(rec: Dictionary) -> void:
	var key: String = rec.key
	var label: Label = rec.label
	if settings != null and settings.is_user_modified(key):
		label.text = "* " + String(rec.base_label)
		label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.5))
	else:
		label.text = String(rec.base_label)
		label.remove_theme_color_override("font_color")


func _push(key: String, v) -> void:
	if _syncing or settings == null:
		return
	if not settings.set_value(key, v):
		return
	# Keep the row's controls in step without retriggering handlers.
	var rec: Dictionary = _rows.get(key, {})
	_syncing = true
	if not rec.is_empty():
		var e: Dictionary = settings.entry(key)
		var current = settings.values[key]
		if rec.has("slider"):
			(rec.slider as HSlider).value = float(current)
		if rec.has("spin"):
			(rec.spin as SpinBox).value = float(current)
		if rec.has("value_button"):
			(rec.value_button as Button).text = _format_number(e, float(current))
		if rec.has("check") and bool(rec.get("toggle", false)):
			(rec.check as Button).text = "On" if bool(current) else "Off"
	_syncing = false
	if not rec.is_empty():
		_mark_modified_label(rec)
	_refresh_index_markers()
	if _editor_key == key:
		_editor_text = _format_number(settings.entry(key), float(settings.values[key]))
		_editor_error.text = ""
		_editor_update_display()
	changed.emit(key, settings.values[key])


func _on_slider(v: float, key: String) -> void:
	_push(key, v)


func _on_spin(v: float, key: String) -> void:
	_push(key, v)


func _on_check(v: bool, key: String) -> void:
	_push(key, v)


func _on_reset_section(section: String) -> void:
	settings.reset_section(section)
	refresh_values()
	changed_all.emit()
	set_status("Section reset to shipped defaults.")


func _on_reset_all() -> void:
	settings.reset_user()
	refresh_values()
	changed_all.emit()
	set_status("Your tweaks are cleared; shipped defaults apply again.")


func _on_factory() -> void:
	settings.reset_all_to_code()
	refresh_values()
	changed_all.emit()
	set_status("Values forced to the defaults written in the game code.")


func _on_export() -> void:
	var text: String = settings.export_text()
	_import_edit.text = text
	settings.save_user()
	var shipped: String = settings.shipped_path
	var err: Error = settings.save_export(shipped)
	if err == OK and not shipped.begins_with("res://"):
		set_status("Saved to %s - put it in source control." % shipped)
		return
	if err == OK:
		set_status("Saved to %s in the project - commit it to source control, then re-export the web build." % shipped)
		return
	# Read-only res:// (exported build): hand the text to the player.
	DisplayServer.clipboard_set(text)
	_try_download(text)
	set_status("res:// is read-only in this build, so the settings file was copied/downloaded instead - save it as settings/game_settings.cfg in source control and re-export.")


func _on_import() -> void:
	var text: String = _import_edit.text.strip_edges()
	if text == "":
		set_status("Nothing to import - paste a settings file first.")
		return
	var n: int = settings.import_text(text)
	if n <= 0:
		set_status("No recognised settings found in that text.")
		return
	refresh_values()
	changed_all.emit()
	set_status("Imported %d settings." % n)


func _try_download(text: String) -> void:
	if not OS.has_feature("web") or not Engine.has_singleton("JavaScriptBridge"):
		return
	var bridge = Engine.get_singleton("JavaScriptBridge")
	var b64 := Marshalls.raw_to_base64(text.to_utf8_buffer())
	var js := ("(()=>{const b=atob('%s');const bytes=Uint8Array.from(b,"
		+ "c=>c.charCodeAt(0));const blob=new Blob([bytes],{type:'text/plain'});"
		+ "const a=document.createElement('a');a.href=URL.createObjectURL(blob);"
		+ "a.download='game_settings.cfg';a.click();})()") % b64
	bridge.call("eval", js, true)
