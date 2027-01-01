extends Node2D

const Descriptions = preload("res://scripts/descriptions.gd")
const MinimapC = preload("res://scripts/minimap.gd")
const ManualC = preload("res://scripts/manual.gd")
const ManualButtonC = preload("res://scripts/manual_button.gd")
const SettingsC = preload("res://scripts/game_settings.gd")
const SettingsScreenC = preload("res://scripts/settings_screen.gd")
const GameSaveC = preload("res://scripts/game_save.gd")
const Responsive = preload("res://scripts/responsive_ui.gd")
const RollC = preload("res://scripts/roll_the_bones.gd")

const AUTOSAVE_INTERVAL := 60.0

var sim = load("res://scripts/kingdom.gd").new()
var build_mode := ""
var placement_tile := Vector2i(-1, -1)
var placement_panel: PanelContainer
var placement_label: Label
var placement_confirm: Button
var selected_tile := Vector2i(-1, -1)
var selected_unit = null # when set, the inspect panel follows this agent
var inspect_panel: PanelContainer
var inspect_title: Label
var inspect_close: Button
var inspect_blurb: Label
var inspect_status: Label
var inspect_units: Label
var inspect_health_row: VBoxContainer
var inspect_health_bar: ProgressBar
var inspect_health_label: Label
var inspect_health_fill: StyleBoxFlat
var inspect_xp_row: VBoxContainer
var inspect_xp_bar: ProgressBar
var inspect_xp_label: Label
var inspect_xp_fill: StyleBoxFlat
var inspect_action: Button
var inspect_action2: Button

# Hero roster card: a full list of the realm's heroes and what they are doing.
var hero_roster_panel: PanelContainer
var hero_roster_list: VBoxContainer
var hero_roster_signature := "__unset__"

# Sim speed (dev tool): 1-3x. The tick timer runs at 1/speed seconds.
const SPEEDS := [1.0, 1.5, 2.0, 3.0]
var sim_speed := 1.0
var tick_timer: Timer
var speed_panel: PanelContainer
var lair_counts_label: Label
var speed_buttons := {}
var speed_label: Label
var fog_check: CheckButton
var minimap: Control

# Event log scrollback (bottom-left): a compact panel fed by sim.event_log.
var log_button: Button
var log_panel: PanelContainer
var log_text: RichTextLabel
var log_scroll: ScrollContainer
var log_last_id := 0

# Player manual card: the book button sits beside the minimap and opens a
# scrollable, searchable reference built from MANUAL.md.
var manual_button: Button
var manual_panel: PanelContainer
var manual_text: RichTextLabel
var manual_scroll: ScrollContainer

# Game settings: loaded layer-by-layer (code < shipped file < saved user
# values) and shown before the realm starts; reopened in-game via Tune.
var settings = null
var settings_screen: PanelContainer
var game_world = null
var game_started := false
var tune_button: Button
var _save_timer: Timer
var save_manager = GameSaveC.new()
var autosave_timer: Timer
var main_menu: PanelContainer
var menu_status: Label
var menu_new_button: Button
var menu_load_button: Button
var menu_settings_button: Button
var menu_card: PanelContainer
var menu_actions: VBoxContainer
var mode_actions: VBoxContainer
var menu_standard_button: Button
var menu_roll_button: Button
var challenge_panel: PanelContainer
var challenge_body: VBoxContainer
var challenge_button: Button
var challenge_bar: ProgressBar
var challenge_toggle: Button
var challenge_collapsed := false
var challenge_dialog: AcceptDialog
var compact_hud: PanelContainer
var compact_stats: Label
var compact_event: Label
var gear_button: Button
var gear_menu: PanelContainer
var gear_load_button: Button
var gear_new_button: Button
var gear_status: Label
var minimap_button: Button
var mobile_minimap_shown := true
var mobile_dock: PanelContainer
var dock_row: HBoxContainer
var build_sheet: PanelContainer
var build_scroll: ScrollContainer
var mobile_build_button: Button
var mobile_log_button: Button
var compact_layout := false
const DOCK_HEIGHT := Responsive.MOBILE_TARGET + 10.0
const MOBILE_RIBBON_TARGET := 34
const MOBILE_RIBBON_HEIGHT := MOBILE_RIBBON_TARGET + 12.0
var last_view_size := Vector2.ZERO

@onready var hud: Control = $UI/Root
@onready var build_bar: HFlowContainer = $UI/Root/BuildBar

@onready var map_view := %MapView
@onready var res_label: Label = %ResLabel
@onready var pop_label: Label = %PopLabel
@onready var hero_label: Label = %HeroLabel
@onready var hero_roster_button: Button = %HeroRosterButton
@onready var event_label: Label = %EventLabel
@onready var farm_button: Button = %FarmButton
@onready var house_button: Button = %HouseButton
@onready var guard_button: Button = %GuardButton
@onready var training_button: Button = %TrainingButton
@onready var tavern_button: Button = %TavernButton
@onready var market_button: Button = %MarketButton
@onready var shrine_button: Button = %ShrineButton
@onready var blacksmith_button: Button = %BlacksmithButton
@onready var wizard_button: Button = %WizardButton
@onready var ranger_button: Button = %RangerButton
@onready var mead_button: Button = %MeadButton
@onready var herbalist_button: Button = %HerbalistButton
@onready var graveyard_button: Button = %GraveyardButton
@onready var sewers_button: Button = %SewersButton
@onready var dev_button: Button = %DevButton

func _ready() -> void:
	if OS.has_feature("web"):
		_sync_web_scale()
		get_window().size_changed.connect(_sync_web_scale, CONNECT_DEFERRED)
		get_window().dpi_changed.connect(_sync_web_scale, CONNECT_DEFERRED)
	hud.theme = Responsive.button_theme()
	# Settings first: the tuning screen is shown before the world exists, so
	# pre-game values (world shape, starting purse) apply cleanly at Start.
	settings = SettingsC.new()
	game_world = load("res://scripts/world.gd").new()
	settings.apply_to(sim, game_world, false)
	get_node("UI/Root").visible = false
	map_view.visible = false
	map_view.set_tick_length(1.0 / sim_speed)
	map_view.tile_clicked.connect(_on_tile_clicked)
	farm_button.pressed.connect(_on_farm_pressed)
	house_button.pressed.connect(_on_house_pressed)
	guard_button.pressed.connect(_on_guard_pressed)
	training_button.pressed.connect(_on_training_pressed)
	tavern_button.pressed.connect(_on_tavern_pressed)
	market_button.pressed.connect(_on_market_pressed)
	shrine_button.pressed.connect(_on_shrine_pressed)
	blacksmith_button.pressed.connect(_on_blacksmith_pressed)
	wizard_button.pressed.connect(_on_wizard_pressed)
	ranger_button.pressed.connect(_on_ranger_pressed)
	mead_button.pressed.connect(_on_mead_pressed)
	herbalist_button.pressed.connect(_on_herbalist_pressed)
	graveyard_button.pressed.connect(_on_graveyard_pressed)
	sewers_button.pressed.connect(_on_sewers_pressed)
	_build_inspect_panel()
	_build_event_log()
	_build_hero_roster()
	_build_manual()
	_build_placement_panel()
	_build_speed_panel()
	_build_tune_button()
	_build_mobile_hud()
	_build_challenge_hud()
	_build_settings_screen()
	_build_main_menu()
	hero_roster_button.pressed.connect(_toggle_hero_roster)
	get_viewport().size_changed.connect(_layout_interface, CONNECT_DEFERRED)
	_layout_interface()
	tick_timer = Timer.new()
	tick_timer.wait_time = 1.0 / sim_speed
	tick_timer.timeout.connect(_on_tick)
	add_child(tick_timer)
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.5
	_save_timer.timeout.connect(func() -> void: settings.save_user())
	add_child(_save_timer)
	autosave_timer = Timer.new()
	autosave_timer.wait_time = AUTOSAVE_INTERVAL
	autosave_timer.timeout.connect(_autosave)
	add_child(autosave_timer)
	settings_screen.set_has_save(save_manager.has_save())
	_show_main_menu()
	if get_tree().has_meta("majesty_restart_realm"):
		var roll_seed := int(get_tree().get_meta("majesty_restart_realm"))
		get_tree().remove_meta("majesty_restart_realm")
		call_deferred("_start_game", roll_seed)
	_refresh()

func _sync_web_scale() -> void:
	Responsive.sync_web_scale(get_window())

func _build_mobile_hud() -> void:
	compact_hud = PanelContainer.new()
	compact_hud.name = "MobileStatus"
	compact_hud.add_theme_stylebox_override("panel", Responsive.surface(Color(0.08, 0.12, 0.15, 0.3), 6))
	compact_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(compact_hud)
	compact_hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var ribbon := HBoxContainer.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compact_hud.add_child(ribbon)
	var status := VBoxContainer.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_theme_constant_override("separation", 2)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ribbon.add_child(status)
	compact_stats = Label.new()
	compact_event = Label.new()
	for label in [compact_stats, compact_event]:
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_outline_color", Color("10161d"))
		label.add_theme_constant_override("outline_size", 4)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		status.add_child(label)
	compact_event.modulate = Color("c3ced7")

	minimap_button = _ribbon_button(preload("res://scripts/minimap_icon.svg"), "Toggle minimap", _toggle_minimap)
	minimap_button.name = "MinimapButton"
	minimap_button.set_pressed_no_signal(mobile_minimap_shown)
	ribbon.add_child(minimap_button)
	gear_button = _ribbon_button(preload("res://scripts/gear.svg"), "Realm tools", _toggle_gear_menu)
	gear_button.name = "GearButton"
	ribbon.add_child(gear_button)
	gear_menu = PanelContainer.new()
	gear_menu.name = "GearMenu"
	gear_menu.add_theme_stylebox_override("panel", Responsive.surface(Color("151e25"), 6))
	gear_menu.hide()
	hud.add_child(gear_menu)
	var tools := VBoxContainer.new()
	gear_menu.add_child(tools)
	tools.add_child(_hud_button("Tune", _open_settings))
	tools.add_child(_hud_button("Dev", _on_dev_pressed))
	tools.add_child(_hud_button("Save", _save_from_gear))
	gear_load_button = _hud_button("Load", _load_from_gear)
	tools.add_child(gear_load_button)
	gear_new_button = _hud_button("New Game", _on_new_game_pressed)
	tools.add_child(gear_new_button)
	gear_status = Label.new()
	gear_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gear_status.add_theme_font_size_override("font_size", 16)
	gear_status.hide()
	tools.add_child(gear_status)
	gear_menu.visibility_changed.connect(_sync_gear_button)
	speed_panel.visibility_changed.connect(_sync_gear_button)

	mobile_dock = PanelContainer.new()
	mobile_dock.name = "MobileDock"
	mobile_dock.add_theme_stylebox_override("panel", Responsive.surface(Color("151e25"), 5))
	hud.add_child(mobile_dock)
	dock_row = HBoxContainer.new()
	dock_row.add_theme_constant_override("separation", 4)
	mobile_dock.add_child(dock_row)
	mobile_build_button = _hud_button("Build", _toggle_build_sheet)
	mobile_build_button.toggle_mode = true
	mobile_log_button = _hud_button("Log", _toggle_event_log)
	mobile_log_button.toggle_mode = true
	for button in [mobile_build_button, _hud_button("Heroes", _toggle_hero_roster),
			mobile_log_button, _hud_button("Guide", _toggle_manual)]:
		dock_row.add_child(button)

	build_sheet = PanelContainer.new()
	build_sheet.name = "BuildSheet"
	build_sheet.add_theme_stylebox_override("panel", Responsive.surface(Color("151e25")))
	build_sheet.hide()
	hud.add_child(build_sheet)
	var body := VBoxContainer.new()
	build_sheet.add_child(body)
	var top := HBoxContainer.new()
	var title := Label.new()
	title.text = "Choose a building"
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size.y = Responsive.TARGET
	close.pressed.connect(build_sheet.hide)
	top.add_child(close)
	body.add_child(top)
	build_scroll = Responsive.scroll_body()
	body.add_child(build_scroll)
	for panel in [inspect_panel, log_panel, hero_roster_panel, manual_panel, placement_panel, speed_panel]:
		hud.move_child(panel, -1)

func _hud_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(48, Responsive.TARGET)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(callback)
	return button

func _ribbon_button(icon: Texture2D, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.icon = icon
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", 17)
	button.custom_minimum_size = Vector2.ONE * (MOBILE_RIBBON_TARGET / Responsive.MOBILE_DENSITY)
	button.accessibility_name = label
	button.tooltip_text = label
	button.toggle_mode = true
	button.pressed.connect(callback)
	return button

func _toggle_build_sheet() -> void:
	mobile_build_button.set_pressed_no_signal(not build_mode.is_empty())
	if build_sheet.visible:
		build_sheet.hide()
		return
	_close_mobile_overlays()
	build_sheet.show()

func _toggle_gear_menu() -> void:
	var opening := not gear_menu.visible and not speed_panel.visible
	_close_mobile_overlays()
	if opening:
		gear_status.hide()
		gear_load_button.disabled = not save_manager.has_save()
		gear_menu.reset_size()
		gear_menu.size.x = 102
		gear_menu.show()

func _save_from_gear() -> void:
	gear_status.text = "Realm saved." if _save_now() else "Could not save the realm."
	gear_load_button.disabled = not save_manager.has_save()
	gear_status.show()

func _load_from_gear() -> void:
	gear_status.text = "Realm loaded." if _load_game() else "Could not load the realm."
	gear_status.show()

func _toggle_minimap() -> void:
	mobile_minimap_shown = not mobile_minimap_shown
	minimap_button.set_pressed_no_signal(mobile_minimap_shown)
	if minimap != null:
		minimap.visible = mobile_minimap_shown

func _sync_gear_button() -> void:
	gear_button.set_pressed_no_signal(gear_menu.visible or speed_panel.visible)

func _close_mobile_overlays() -> void:
	if not compact_layout:
		return
	build_sheet.hide()
	_close_inspect()
	_close_manual()
	_close_hero_roster()
	_close_event_log()
	gear_menu.hide()
	speed_panel.hide()

func _layout_interface() -> void:
	var view := get_viewport_rect().size
	if game_started and last_view_size != Vector2.ZERO and last_view_size != view:
		map_view.reframe_after_resize(view - last_view_size)
	last_view_size = view
	var was_compact := compact_layout
	compact_layout = Responsive.compact(view)
	if was_compact != compact_layout:
		_apply_interface_density()
	for control in [$UI/Root/Header, dev_button, tune_button, manual_button]:
		control.visible = not compact_layout
	_sync_log_buttons()
	compact_hud.visible = compact_layout
	_layout_challenge_hud()
	mobile_dock.visible = compact_layout
	mobile_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	mobile_dock.offset_top = -DOCK_HEIGHT
	if compact_layout:
		if not was_compact:
			speed_panel.hide()
		_place_rect(gear_menu, Rect2(view.x - 108, MOBILE_RIBBON_HEIGHT + 4, 102, 0))
		if build_bar.get_parent() != build_scroll:
			build_bar.reparent(build_scroll, false)
		build_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		build_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		build_bar.alignment = FlowContainer.ALIGNMENT_BEGIN
		var width := minf(545, view.x - 16)
		var height := clampf(view.y - DOCK_HEIGHT - MOBILE_RIBBON_HEIGHT - 12, 60, 394)
		_place_rect(build_sheet, Rect2((view.x - width) / 2,
			view.y - DOCK_HEIGHT - height - 6, width, height))
	else:
		gear_menu.hide()
		build_sheet.hide()
		if build_bar.get_parent() != hud:
			build_bar.reparent(hud, false)
			hud.move_child(build_bar, 1)
		build_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		build_bar.offset_left = 12
		build_bar.offset_top = -200
		build_bar.offset_right = -344
		build_bar.offset_bottom = -12
		build_bar.alignment = FlowContainer.ALIGNMENT_CENTER
	event_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_button.offset_top = -258
	log_button.offset_bottom = -202
	if minimap != null:
		_layout_minimap()
	_layout_inspect_panel()
	_layout_event_log()
	_layout_hero_roster()
	_layout_manual_panel()
	_layout_placement_panel()
	_layout_speed_panel()
	if menu_card != null:
		menu_card.custom_minimum_size.x = minf(480, view.x - 24)

func _apply_interface_density() -> void:
	var density := Responsive.MOBILE_DENSITY if compact_layout else 1.0
	hud.theme = Responsive.button_theme(density)
	main_menu.theme = hud.theme
	Responsive.scale_controls(hud, density)
	Responsive.scale_controls(main_menu, density)
	manual_text.text = ManualC.to_bbcode(ManualC.load_markdown(), density)

func _place_rect(control: Control, rect: Rect2) -> void:
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.position = rect.position
	control.size = rect.size

func _center_card(control: Control, width: float, height: float) -> void:
	var view := get_viewport_rect().size
	var dimensions := Vector2(minf(width, view.x - 16), minf(height, view.y - 16))
	_place_rect(control, Rect2((view - dimensions) / 2.0, dimensions))

func _start_game(roll_seed := -1) -> void:
	var next_sim = sim if not game_started else load("res://scripts/kingdom.gd").new()
	var next_world = game_world if not game_started else load("res://scripts/world.gd").new()
	if roll_seed >= 0:
		next_sim.challenge = RollC.begin(roll_seed)
	settings.apply_to(next_sim, next_world, false)
	next_world.generate(int(settings.get_value("world_seed", 20261114)))
	next_sim.attach_world(next_world)
	challenge_collapsed = false
	_update_challenge_toggle()
	_enter_realm(next_sim, next_world)
	settings_screen.set_status("")
	if roll_seed >= 0:
		_show_challenge()

func _save_now() -> bool:
	if not game_started:
		return false
	var err: Error = save_manager.save_game(sim, game_world)
	if settings_screen != null:
		settings_screen.set_has_save(save_manager.has_save())
		settings_screen.set_status("Realm saved." if err == OK \
			else "Could not save the realm.")
	return err == OK

func _autosave() -> void:
	if not game_started or main_menu.visible:
		return
	save_manager.save_game(sim, game_world)
	if settings_screen != null:
		settings_screen.set_has_save(save_manager.has_save())

func _load_game() -> bool:
	if save_manager == null or not save_manager.has_save():
		return false
	var loaded: Dictionary = save_manager.load_game(settings)
	if loaded.is_empty():
		if settings_screen != null:
			settings_screen.set_status("The saved realm could not be loaded.")
		return false
	_enter_realm(loaded.sim, loaded.world)
	settings_screen.set_status("Saved realm loaded with current settings.")
	return true

func _enter_realm(next_sim, next_world) -> void:
	_close_mobile_overlays()
	build_mode = ""
	_clear_placement()
	_close_inspect()
	_close_manual()
	_close_event_log()
	_close_hero_roster()
	challenge_dialog.hide()
	sim = next_sim
	game_world = next_world
	game_started = true
	main_menu.visible = false
	map_view.visible = true
	_setup_map_view()
	if minimap != null:
		get_node("UI/Root").remove_child(minimap)
		minimap.queue_free()
		minimap = null
	_build_minimap()
	fog_check.set_pressed_no_signal(sim.fog_enabled)
	get_node("UI/Root").visible = true
	settings_screen.visible = false
	settings_screen.set_in_game(true)
	settings_screen.set_has_save(save_manager.has_save())
	tick_timer.start()
	autosave_timer.start()
	_refresh()
	_refresh_inspect()

func _setup_map_view() -> void:
	map_view.setup(game_world, sim)
	map_view.set_tick_length(1.0 / sim_speed)
	if compact_layout:
		map_view.scale = Vector2.ONE * 1.35
	map_view.center_on(sim.keep_pos)

func _build_tune_button() -> void:
	tune_button = Button.new()
	tune_button.name = "TuneButton"
	tune_button.text = "Tune"
	tune_button.tooltip_text = "Game settings — most values apply live."
	tune_button.add_theme_font_size_override("font_size", 20)
	tune_button.pressed.connect(_open_settings)
	get_node("UI/Root").add_child(tune_button)
	tune_button.anchor_left = 1.0
	tune_button.anchor_right = 1.0
	tune_button.offset_left = -158.0
	tune_button.offset_right = -84.0
	tune_button.offset_top = 12.0
	tune_button.offset_bottom = 60.0

func _build_settings_screen() -> void:
	settings_screen = SettingsScreenC.new()
	settings_screen.name = "SettingsScreen"
	get_node("UI").add_child(settings_screen)
	settings_screen.anchor_left = 0.0
	settings_screen.anchor_right = 1.0
	settings_screen.anchor_top = 0.0
	settings_screen.anchor_bottom = 1.0
	settings_screen.setup(settings, false)
	settings_screen.visible = false
	settings_screen.start_requested.connect(_on_settings_start)
	settings_screen.restart_requested.connect(_on_restart_requested)
	settings_screen.load_requested.connect(_load_game)
	settings_screen.save_requested.connect(_save_now)
	settings_screen.changed.connect(_on_setting_changed)
	settings_screen.changed_all.connect(_on_settings_changed_all)

func _build_main_menu() -> void:
	main_menu = PanelContainer.new()
	main_menu.name = "MainMenu"
	main_menu.theme = hud.theme
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.07, 0.1, 1.0)
	main_menu.add_theme_stylebox_override("panel", bg)
	get_node("UI").add_child(main_menu)
	main_menu.anchor_left = 0.0
	main_menu.anchor_right = 1.0
	main_menu.anchor_top = 0.0
	main_menu.anchor_bottom = 1.0
	var center := CenterContainer.new()
	var card := PanelContainer.new()
	menu_card = card
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.09, 0.1, 0.14, 0.98)
	card_style.set_corner_radius_all(10)
	card_style.content_margin_left = 18.0
	card_style.content_margin_right = 18.0
	card_style.content_margin_top = 16.0
	card_style.content_margin_bottom = 16.0
	card.add_theme_stylebox_override("panel", card_style)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "Realm Builder"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Raise a kingdom. Guide it indirectly. Survive the wilds."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78))
	vb.add_child(subtitle)
	menu_actions = VBoxContainer.new()
	menu_actions.add_theme_constant_override("separation", 10)
	vb.add_child(menu_actions)
	menu_new_button = _menu_button("New Game")
	menu_new_button.name = "NewGameButton"
	menu_new_button.pressed.connect(_on_new_game_pressed)
	menu_actions.add_child(menu_new_button)
	menu_load_button = _menu_button("Load Game")
	menu_load_button.name = "LoadGameButton"
	menu_load_button.pressed.connect(_on_load_game_pressed)
	menu_actions.add_child(menu_load_button)
	menu_settings_button = _menu_button("Game Settings")
	menu_settings_button.name = "GameSettingsButton"
	menu_settings_button.pressed.connect(_on_menu_settings_pressed)
	menu_actions.add_child(menu_settings_button)
	mode_actions = VBoxContainer.new()
	mode_actions.add_theme_constant_override("separation", 10)
	vb.add_child(mode_actions)
	menu_standard_button = _menu_button("Standard Playtesting")
	menu_standard_button.tooltip_text = "Start an open-ended realm with your current settings."
	menu_standard_button.pressed.connect(func() -> void: _start_game())
	mode_actions.add_child(menu_standard_button)
	menu_roll_button = _menu_button("Roll the Bones")
	menu_roll_button.tooltip_text = "Roll construction bans, enemy lairs, and a goal."
	menu_roll_button.pressed.connect(func() -> void: _start_game(randi()))
	mode_actions.add_child(menu_roll_button)
	var back := _menu_button("Back")
	back.pressed.connect(_on_mode_back_pressed)
	mode_actions.add_child(back)
	menu_status = Label.new()
	menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_status.add_theme_font_size_override("font_size", 16)
	menu_status.add_theme_color_override("font_color", Color(0.82, 0.55, 0.45))
	menu_status.visible = false
	vb.add_child(menu_status)
	card.add_child(vb)
	center.add_child(card)
	var scroll := Responsive.scroll_body()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	main_menu.add_child(scroll)

func _menu_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 52
	b.add_theme_font_size_override("font_size", 20)
	return b

func _show_main_menu() -> void:
	if main_menu == null:
		return
	var has_save: bool = save_manager != null and save_manager.has_save()
	main_menu.visible = true
	menu_actions.show()
	mode_actions.hide()
	settings_screen.visible = false
	settings_screen.set_in_game(false)
	menu_load_button.disabled = not has_save
	menu_load_button.tooltip_text = "Resume the saved realm using the current settings." \
		if has_save else "No saved realm yet."
	menu_status.visible = false
	menu_status.text = ""

func _on_new_game_pressed() -> void:
	_close_mobile_overlays()
	main_menu.show()
	menu_actions.hide()
	mode_actions.show()
	menu_status.hide()

func _on_mode_back_pressed() -> void:
	if game_started:
		main_menu.hide()
	else:
		_show_main_menu()

func _on_load_game_pressed() -> void:
	main_menu.visible = false
	if not _load_game():
		_show_main_menu()
		menu_status.text = "No saved realm could be loaded."
		menu_status.visible = true

func _on_menu_settings_pressed() -> void:
	main_menu.visible = false
	_open_settings()

func _open_settings() -> void:
	if settings_screen == null:
		return
	_close_mobile_overlays()
	settings_screen.set_in_game(game_started)
	settings_screen.refresh_values()
	settings_screen.visible = true

func _on_settings_start() -> void:
	# Flush right away so a refresh/close immediately afterwards cannot
	# lose the last tweak to the debounce below.
	settings.save_user()
	if game_started:
		settings_screen.visible = false
	else:
		_show_main_menu()

func _on_restart_requested() -> void:
	settings.save_user()
	get_tree().set_meta("majesty_restart_realm", int(sim.challenge.get("seed", -1)))
	get_tree().reload_current_scene()

func _on_setting_changed(_key: String, _value) -> void:
	settings.apply_to(sim, game_world, game_started)
	_schedule_settings_save()
	if game_started:
		_refresh()

func _on_settings_changed_all() -> void:
	settings.apply_to(sim, game_world, game_started)
	settings.save_user()
	if game_started:
		fog_check.set_pressed_no_signal(sim.fog_enabled)
		_refresh()

func _schedule_settings_save() -> void:
	if _save_timer != null:
		_save_timer.start()
	else:
		settings.save_user()

func _on_farm_pressed() -> void:
	_toggle_build("farm")

func _on_house_pressed() -> void:
	_toggle_build("house")

func _on_guard_pressed() -> void:
	_toggle_build("guardhouse")

func _on_training_pressed() -> void:
	_toggle_build("training_hall")

func _on_tavern_pressed() -> void:
	_toggle_build("tavern")

func _on_market_pressed() -> void:
	_toggle_build("market")

func _on_shrine_pressed() -> void:
	_toggle_build("shrine")

func _on_blacksmith_pressed() -> void:
	_toggle_build("blacksmith")

func _on_wizard_pressed() -> void:
	_toggle_build("wizard_tower")

func _on_ranger_pressed() -> void:
	_toggle_build("ranger_hut")

func _on_mead_pressed() -> void:
	_toggle_build("mead_hall")

func _on_herbalist_pressed() -> void:
	_toggle_build("herbalist_grove")

func _on_graveyard_pressed() -> void:
	_toggle_build("graveyard")

func _on_sewers_pressed() -> void:
	_toggle_build("sewers")

func _toggle_build(kind: String) -> void:
	if sim.building_banned(kind):
		return
	if compact_layout:
		build_sheet.hide()
	build_mode = "" if build_mode == kind else kind
	_clear_placement()
	_close_manual()
	if build_mode != "":
		_close_inspect()
		_close_event_log()
		_close_hero_roster()
	_refresh()

func _on_tile_clicked(p: Vector2i) -> void:
	_close_hero_roster()
	_close_manual()
	if build_mode != "":
		# First tap only stages the building. The check button commits, so a
		# mis-tap (or an invalid red preview) never spends gold.
		placement_tile = p
		_refresh_placement()
		return
	_inspect(p)

func _confirm_placement() -> void:
	if build_mode == "" or placement_tile.x < 0:
		return
	if sim.build_at(build_mode, placement_tile):
		build_mode = ""
		_clear_placement()
		map_view.queue_redraw()
		minimap.queue_redraw()
		_refresh()
	else:
		_refresh_placement()
		_refresh()

func _cancel_placement() -> void:
	build_mode = ""
	_clear_placement()
	_refresh()

func _clear_placement() -> void:
	placement_tile = Vector2i(-1, -1)
	if map_view != null:
		map_view.set_placement("", Vector2i(-1, -1), false)
	if placement_panel != null:
		placement_panel.visible = false
	_sync_log_buttons()

func _refresh_placement() -> void:
	if build_mode == "" or placement_tile.x < 0:
		_clear_placement()
		return
	var reason: String = sim.build_block_reason(placement_tile, build_mode)
	var cost: int = sim.build_costs[build_mode]
	if reason == "" and sim.gold < cost:
		reason = "Not enough gold"
	var valid: bool = reason == ""
	map_view.set_placement(build_mode, placement_tile, valid)
	placement_label.text = "Tap ✓ to place %s" % Descriptions.building_title(build_mode) \
		if valid else reason
	placement_confirm.disabled = not valid
	placement_panel.visible = true
	_sync_log_buttons()

func _on_tick() -> void:
	if main_menu.visible or challenge_dialog.visible:
		return
	map_view.begin_tick()
	sim.update()
	map_view.queue_redraw()
	minimap.queue_redraw()
	_refresh()
	_refresh_inspect()

func _refresh() -> void:
	_refresh_challenge()
	res_label.text = "Gold %d  |  Fed %d/%d  |  Farms %d" % [
		sim.gold, mini(sim.fed_capacity(), sim.pop), sim.pop, sim.farms]
	pop_label.text = "People %d / %d  |  Houses %d" % [sim.pop, sim.pop_cap, sim.houses]
	hero_label.text = "Heroes %d / %d" % [sim.hero_count(), sim.hero_cap()]
	event_label.text = sim.last_event if sim.last_event != "" else "Drag to explore, pinch to zoom"
	compact_stats.text = "Gold %d · Fed %d/%d · Heroes %d/%d" % [sim.gold,
		mini(sim.fed_capacity(), sim.pop), sim.pop, sim.hero_count(), sim.hero_cap()]
	compact_event.text = event_label.text if build_mode.is_empty() else "Building: %s — tap a tile" % build_mode.replace("_", " ")
	mobile_build_button.set_pressed_no_signal(not build_mode.is_empty())
	_refresh_event_log()
	_refresh_hero_roster()
	_refresh_lair_counts()
	if placement_tile.x >= 0:
		_refresh_placement()
	farm_button.set_pressed_no_signal(build_mode == "farm")
	house_button.set_pressed_no_signal(build_mode == "house")
	guard_button.set_pressed_no_signal(build_mode == "guardhouse")
	training_button.set_pressed_no_signal(build_mode == "training_hall")
	tavern_button.set_pressed_no_signal(build_mode == "tavern")
	market_button.set_pressed_no_signal(build_mode == "market")
	shrine_button.set_pressed_no_signal(build_mode == "shrine")
	blacksmith_button.set_pressed_no_signal(build_mode == "blacksmith")
	wizard_button.set_pressed_no_signal(build_mode == "wizard_tower")
	ranger_button.set_pressed_no_signal(build_mode == "ranger_hut")
	mead_button.set_pressed_no_signal(build_mode == "mead_hall")
	herbalist_button.set_pressed_no_signal(build_mode == "herbalist_grove")
	graveyard_button.set_pressed_no_signal(build_mode == "graveyard")
	sewers_button.set_pressed_no_signal(build_mode == "sewers")
	var kinds := {"farm": farm_button, "house": house_button, "guardhouse": guard_button,
		"training_hall": training_button,
		"tavern": tavern_button, "market": market_button, "shrine": shrine_button,
		"blacksmith": blacksmith_button, "wizard_tower": wizard_button,
		"ranger_hut": ranger_button, "mead_hall": mead_button,
		"herbalist_grove": herbalist_button, "graveyard": graveyard_button,
		"sewers": sewers_button}
	var short_names := {"farm": "Farm", "house": "House", "guardhouse": "Guard",
		"training_hall": "Training", "tavern": "Tavern", "market": "Market",
		"shrine": "Shrine", "blacksmith": "Forge", "wizard_tower": "Tower",
		"ranger_hut": "Ranger", "mead_hall": "Mead", "herbalist_grove": "Grove",
		"graveyard": "Grave", "sewers": "Sewers"}
	for kind in kinds:
		var btn: Button = kinds[kind]
		var banned: bool = sim.building_banned(kind)
		btn.disabled = banned or sim.gold < sim.build_cost(kind)
		btn.text = "%s · Banned" % short_names[kind] if banned \
			else "%s %dg" % [short_names[kind], sim.build_cost(kind)]

func _build_challenge_hud() -> void:
	challenge_panel = PanelContainer.new()
	challenge_panel.name = "ObjectiveMeter"
	challenge_panel.add_theme_stylebox_override("panel", Responsive.surface(Color("151e25"), 4))
	challenge_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	challenge_panel.hide()
	hud.add_child(challenge_panel)
	var row := HBoxContainer.new()
	challenge_panel.add_child(row)
	challenge_body = VBoxContainer.new()
	challenge_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(challenge_body)
	challenge_button = _hud_button("Goal", _show_challenge)
	challenge_button.add_theme_font_size_override("font_size", 22)
	challenge_body.add_child(challenge_button)
	challenge_bar = ProgressBar.new()
	challenge_bar.show_percentage = false
	challenge_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	challenge_bar.add_theme_stylebox_override("background", Responsive.surface(Color("27343d"), 1))
	challenge_bar.add_theme_stylebox_override("fill", Responsive.surface(Color("d1a75d"), 1))
	challenge_body.add_child(challenge_bar)
	challenge_toggle = _ribbon_button(null, "Collapse objective meter", _toggle_challenge_meter)
	row.add_child(challenge_toggle)
	_update_challenge_toggle()
	compact_hud.resized.connect(_layout_challenge_hud)
	challenge_dialog = AcceptDialog.new()
	challenge_dialog.title = "Roll the Bones"
	challenge_dialog.dialog_autowrap = true
	challenge_dialog.ok_button_text = "Close"
	add_child(challenge_dialog)

func _layout_challenge_hud() -> void:
	var parent: Control = hud if compact_layout else $UI/Root/Header
	if challenge_panel.get_parent() != parent:
		challenge_panel.reparent(parent, false)
		parent.move_child(challenge_panel, compact_hud.get_index() + 1 if compact_layout else event_label.get_index())
	var toggle_parent := minimap_button.get_parent() if compact_layout else challenge_body.get_parent()
	if challenge_toggle.get_parent() != toggle_parent:
		challenge_toggle.reparent(toggle_parent, false)
		if compact_layout:
			toggle_parent.move_child(challenge_toggle, minimap_button.get_index())
	_update_challenge_visibility()
	challenge_body.custom_minimum_size.x = 116 if compact_layout else 200
	challenge_bar.custom_minimum_size.y = 4 if compact_layout else 8
	if compact_layout:
		var y := maxf(MOBILE_RIBBON_HEIGHT, compact_hud.size.y) + 4
		_place_rect(challenge_panel, Rect2(Vector2(8, y), Vector2.ZERO))
		challenge_panel.reset_size()

func _toggle_challenge_meter() -> void:
	challenge_collapsed = not challenge_collapsed
	_update_challenge_toggle()
	_layout_challenge_hud()

func _update_challenge_toggle() -> void:
	challenge_body.visible = not challenge_collapsed
	challenge_toggle.set_pressed_no_signal(not challenge_collapsed)
	challenge_toggle.icon = preload("res://scripts/chevron_down.svg") if challenge_collapsed \
		else preload("res://scripts/chevron_up.svg")
	var action := "Expand objective meter" if challenge_collapsed else "Collapse objective meter"
	challenge_toggle.tooltip_text = action
	challenge_toggle.accessibility_name = action

func _update_challenge_visibility() -> void:
	var active: bool = not sim.challenge.is_empty()
	challenge_panel.visible = active and (not compact_layout or not challenge_collapsed)
	challenge_toggle.visible = active

func _refresh_challenge() -> void:
	_update_challenge_visibility()
	if sim.challenge.is_empty():
		return
	var progress := "%d/%d" % [sim.challenge.progress, sim.challenge.goal.target]
	var text := "Goal complete!" if sim.challenge.won else "Goal: " + progress
	challenge_button.text = text
	challenge_button.tooltip_text = "Roll the Bones — " + text
	challenge_bar.max_value = sim.challenge.goal.target
	challenge_bar.value = sim.challenge.progress

func _show_challenge() -> void:
	if sim.challenge.is_empty():
		return
	var goal: Dictionary = sim.challenge.goal
	var objective := ""
	match goal.type:
		"gold": objective = "Earn %d gold in total (excluding your starting purse)." % goal.target
		"food": objective = "Deliver %d food to the palace." % goal.target
		"heroes": objective = "Attract %d heroes over the course of the run." % goal.target
		"build": objective = "Finish %d new buildings of this type: %s." % [
			goal.target, Descriptions.building_title(goal.kind)]
		"purge": objective = "Destroy every lair of this type: %s. They won't respawn." % \
				sim.DEN_KINDS[goal.kind].title
	var density_bonus := roundi((sim._challenge_density() - 1.0) * 100.0)
	var bans := PackedStringArray()
	for kind in sim.challenge.bans:
		bans.append(Descriptions.building_title(kind))
	var enemies := PackedStringArray()
	for kind in sim.challenge.enemies:
		enemies.append(sim.DEN_KINDS[kind].title)
	var status := "Objective complete!" if sim.challenge.won else "Progress: %d / %d" % [
		sim.challenge.progress, goal.target]
	var roster := ", ".join(enemies) if not enemies.is_empty() else "None"
	if density_bonus > 0 and not enemies.is_empty():
		roster += " (+%d%% lair density)" % density_bonus
	challenge_dialog.dialog_text = "%s\n%s\n\nBanned: %s\n\nEnemy lairs: %s\n\nRaids and wild ecology are active for this run." % [
		objective, status, ", ".join(bans), roster]
	challenge_dialog.popup_centered(Vector2i(int(minf(460, get_viewport_rect().size.x - 24)), 0))

# --- Tap-to-inspect -------------------------------------------------------

func _build_inspect_panel() -> void:
	inspect_panel = PanelContainer.new()
	inspect_panel.name = "InspectPanel"
	inspect_panel.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	inspect_title = Label.new()
	inspect_title.add_theme_font_size_override("font_size", 26)
	inspect_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspect_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inspect_close = Button.new()
	inspect_close.text = "X"
	inspect_close.accessibility_name = "Close inspector"
	inspect_close.custom_minimum_size = Vector2(48, 48)
	inspect_close.pressed.connect(_close_inspect)
	top.add_child(inspect_title)
	top.add_child(inspect_close)
	inspect_health_row = VBoxContainer.new()
	inspect_health_row.add_theme_constant_override("separation", 2)
	inspect_health_label = Label.new()
	inspect_health_label.add_theme_font_size_override("font_size", 18)
	inspect_health_bar = ProgressBar.new()
	inspect_health_bar.custom_minimum_size = Vector2(0, 16)
	inspect_health_bar.show_percentage = false
	inspect_health_bar.max_value = 1.0
	inspect_health_bar.value = 1.0
	var health_bg := StyleBoxFlat.new()
	health_bg.bg_color = Color(0.1, 0.1, 0.12, 0.9)
	health_bg.set_corner_radius_all(3)
	inspect_health_fill = StyleBoxFlat.new()
	inspect_health_fill.bg_color = Color(0.35, 0.82, 0.42)
	inspect_health_fill.set_corner_radius_all(3)
	inspect_health_bar.add_theme_stylebox_override("background", health_bg)
	inspect_health_bar.add_theme_stylebox_override("fill", inspect_health_fill)
	inspect_health_row.add_child(inspect_health_label)
	inspect_health_row.add_child(inspect_health_bar)
	inspect_xp_row = VBoxContainer.new()
	inspect_xp_row.add_theme_constant_override("separation", 2)
	inspect_xp_label = Label.new()
	inspect_xp_label.add_theme_font_size_override("font_size", 18)
	inspect_xp_bar = ProgressBar.new()
	inspect_xp_bar.custom_minimum_size = Vector2(0, 16)
	inspect_xp_bar.show_percentage = false
	inspect_xp_bar.max_value = 1.0
	inspect_xp_bar.value = 0.0
	var xp_bg := StyleBoxFlat.new()
	xp_bg.bg_color = Color(0.1, 0.1, 0.12, 0.9)
	xp_bg.set_corner_radius_all(3)
	inspect_xp_fill = StyleBoxFlat.new()
	inspect_xp_fill.bg_color = Color(0.42, 0.55, 0.92)
	inspect_xp_fill.set_corner_radius_all(3)
	inspect_xp_bar.add_theme_stylebox_override("background", xp_bg)
	inspect_xp_bar.add_theme_stylebox_override("fill", inspect_xp_fill)
	inspect_xp_row.add_child(inspect_xp_label)
	inspect_xp_row.add_child(inspect_xp_bar)
	inspect_blurb = _make_body_label()
	inspect_status = _make_body_label()
	inspect_units = _make_body_label()
	inspect_action = Button.new()
	inspect_action.custom_minimum_size.y = 48
	inspect_action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspect_action.add_theme_font_size_override("font_size", 20)
	inspect_action.visible = false
	inspect_action.pressed.connect(_on_inspect_action)
	inspect_action2 = Button.new()
	inspect_action2.custom_minimum_size.y = 48
	inspect_action2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspect_action2.add_theme_font_size_override("font_size", 20)
	inspect_action2.visible = false
	inspect_action2.pressed.connect(_on_inspect_action2)
	var body := vb
	vb = VBoxContainer.new()
	vb.add_child(top)
	var scroll := Responsive.scroll_body()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	vb.add_child(scroll)
	body.add_child(inspect_health_row)
	body.add_child(inspect_xp_row)
	body.add_child(inspect_blurb)
	body.add_child(inspect_status)
	body.add_child(inspect_action)
	body.add_child(inspect_action2)
	body.add_child(inspect_units)
	inspect_panel.add_child(vb)
	get_node("UI/Root").add_child(inspect_panel)
	_layout_inspect_panel()

func _make_body_label() -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 20)
	return l

func _show_health(label: String, current: int, maximum: int) -> void:
	if inspect_health_row == null:
		return
	if maximum <= 0:
		_hide_health()
		return
	inspect_health_row.visible = true
	inspect_health_label.text = Descriptions.health_text(current, maximum, label)
	inspect_health_bar.max_value = float(maximum)
	inspect_health_bar.value = clampf(float(current), 0.0, float(maximum))
	inspect_health_fill.bg_color = _health_color(float(current) / float(maximum))

func _hide_health() -> void:
	if inspect_health_row != null:
		inspect_health_row.visible = false

func _show_xp(current: int, needed: int) -> void:
	if inspect_xp_row == null:
		return
	if needed <= 0:
		_hide_xp()
		return
	inspect_xp_row.visible = true
	inspect_xp_label.text = "XP %d / %d" % [current, needed]
	inspect_xp_bar.max_value = float(needed)
	inspect_xp_bar.value = clampf(float(current), 0.0, float(needed))

func _hide_xp() -> void:
	if inspect_xp_row != null:
		inspect_xp_row.visible = false

func _health_color(ratio: float) -> Color:
	if ratio <= 0.25:
		return Color(0.9, 0.25, 0.2)
	if ratio <= 0.5:
		return Color(0.92, 0.72, 0.2)
	return Color(0.35, 0.82, 0.42)

func _layout_inspect_panel() -> void:
	if inspect_panel == null:
		return
	var vp := get_viewport_rect().size
	var background := Color("151e25")
	background.a = 0.5 if compact_layout else 1.0
	inspect_panel.add_theme_stylebox_override("panel", Responsive.surface(background, 6 if compact_layout else 10))
	inspect_title.add_theme_font_size_override("font_size", 14 if compact_layout else 26)
	inspect_title.max_lines_visible = 2 if compact_layout else -1
	inspect_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if compact_layout else TextServer.OVERRUN_NO_TRIMMING
	for label in [inspect_blurb, inspect_status, inspect_units, inspect_health_label, inspect_xp_label]:
		label.add_theme_font_size_override("font_size", 12 if compact_layout else 20)
	for label in [inspect_title, inspect_blurb, inspect_status, inspect_units, inspect_health_label, inspect_xp_label]:
		if compact_layout:
			label.add_theme_color_override("font_outline_color", Color("10161d"))
			label.add_theme_constant_override("outline_size", 3)
		else:
			label.remove_theme_color_override("font_outline_color")
			label.remove_theme_constant_override("outline_size")
	for action in [inspect_action, inspect_action2, inspect_close]:
		action.add_theme_font_size_override("font_size", 12 if compact_layout else 20)
	for bar in [inspect_health_bar, inspect_xp_bar]:
		bar.custom_minimum_size.y = 8 if compact_layout else 16
	if not compact_layout:
		inspect_panel.anchor_left = 1.0
		inspect_panel.anchor_right = 1.0
		inspect_panel.anchor_top = 0.0
		inspect_panel.anchor_bottom = 1.0
		inspect_panel.offset_left = -340.0
		inspect_panel.offset_right = -16.0
		inspect_panel.offset_top = 72.0
		var minimap_reserve: float = minimap.custom_minimum_size.y + 20.0 if minimap != null else 205.0
		var height := minf((vp.y - 282.0) * 1.5, vp.y - 72.0 - minimap_reserve)
		inspect_panel.offset_bottom = 72.0 + height - vp.y
	else:
		var width := minf(218.0, vp.x * 0.62)
		var height := clampf((vp.y - DOCK_HEIGHT) * 0.55, 108.0, 155.0) * 1.5
		var bottom := vp.y - DOCK_HEIGHT - 6
		var top_limit := MOBILE_RIBBON_HEIGHT + 6
		var x := vp.x - width - 8
		if minimap != null and bottom - height < minimap.get_global_rect().end.y + 4:
			var beside_map: float = minimap.position.x - width - 4
			if beside_map >= 180:
				x = beside_map
			else:
				top_limit = minimap.get_global_rect().end.y + 4
		height = minf(height, maxf(0, bottom - top_limit))
		_place_rect(inspect_panel, Rect2(x, bottom - height, width, height))

func _agents_here(p: Vector2i) -> Array:
	# Goblins and wild creatures in ground no one has charted stay hidden
	# even when tapped blind.
	var here := []
	for a in sim.agents:
		if a.inside.x >= 0 or a.tile() != p:
			continue
		if (a.kind == "goblin" or a.kind == "creature" or a.kind == "rat" \
				or (a.kind == "undead" and a.undead_side == "hostile") \
				or (a.kind == "hero" and not a.kingdom_owned)) \
				and not sim.explored_at(p):
			continue
		here.append(a)
	return here

func _inspect(p: Vector2i) -> void:
	# A click anywhere on a multi-tile structure inspects the whole building.
	var origin: Vector2i = sim.building_origin_at(p)
	if origin.x >= 0:
		p = origin
	var known: bool = sim.explored_at(p)
	var b = sim.buildings.get(p)
	var den = sim.dens.get(p) if known else null
	var pile_gold: int = int(sim.loot_piles.get(p, 0)) if known else 0
	var here := _agents_here(p)
	if b != null:
		here += sim.agents_inside(p)
	var workable: bool = sim.can_drain_swamp(p) or sim.can_clear_forest(p) \
		or sim.terrain_works.has(p)
	var explore_here: bool = sim.explore_bounties.has(p) \
		or sim.can_post_explore_bounty(p)
	if b == null and den == null and pile_gold <= 0 and here.is_empty() \
			and not workable and not explore_here:
		_close_inspect()
		return
	# A click on a building, den, or loot pile pins the tile; a unit standing
	# on it is listed underneath, never followed. Only a bare unit click
	# follows.
	selected_unit = null if (b != null or den != null or pile_gold > 0 \
		or here.is_empty()) else here[0]
	if selected_unit != null:
		_inspect_agent(selected_unit)
		return
	selected_tile = p
	map_view.selected = p
	_fill_tile_inspect(b, den, pile_gold)
	_show_units(here, true)
	_refresh_action(p, den)

func _fill_tile_inspect(b, den, pile_gold: int) -> void:
	_hide_health()
	_hide_xp()
	if b != null:
		inspect_title.text = Descriptions.building_title(b.kind)
		inspect_blurb.text = Descriptions.building_blurb(b.kind)
		inspect_status.text = Descriptions.building_status(b.kind, selected_tile, b, sim)
		if b.get("complete", false):
			var bmax: int = int(b.get("max_hp", sim.building_max_hp(b.kind)))
			_show_health("Structure", int(b.get("hp", bmax)), bmax)
	elif den != null:
		var kind_key: String = den.get("kind", "goblin_den")
		inspect_title.text = Descriptions.den_title(kind_key)
		inspect_blurb.text = Descriptions.den_blurb(kind_key)
		inspect_status.text = Descriptions.den_status(den, selected_tile, sim)
		var dmax: int = int(den.get("max_hp", sim.den_hp))
		_show_health("Lair", int(den.get("hp", dmax)), dmax)
	elif pile_gold > 0:
		inspect_title.text = Descriptions.loot_title()
		inspect_blurb.text = Descriptions.loot_blurb()
		inspect_status.text = Descriptions.loot_status(pile_gold)
	elif sim.explore_bounties.has(selected_tile) \
			or not sim.explored_at(selected_tile):
		var reward: int = int(sim.explore_bounties.get(
			selected_tile, {}).get("reward", 0))
		inspect_title.text = Descriptions.explore_bounty_title()
		inspect_blurb.text = Descriptions.explore_bounty_blurb()
		inspect_status.text = Descriptions.explore_bounty_status(reward, sim)
	else:
		var t: int = sim.world.get_terrain(selected_tile)
		inspect_title.text = Descriptions.terrain_title(t)
		inspect_blurb.text = Descriptions.terrain_blurb(t)
		inspect_status.text = Descriptions.terrain_status(t, sim, selected_tile)

func _refresh_action(p: Vector2i, den) -> void:
	# One-tap actions live on the inspector card: demolition for friendly
	# buildings (except the Palace), bounty flags on lairs, and terrain work.
	if inspect_action2 != null:
		inspect_action2.visible = false
	var b: Dictionary = sim.buildings.get(p, {})
	if not b.is_empty():
		if b.kind == "castle":
			inspect_action.visible = false
		else:
			inspect_action.text = "Demolish %s" % Descriptions.building_title(b.kind)
			inspect_action.visible = true
			inspect_action.disabled = false
		return
	if den != null:
		if not dens_reachable(p):
			inspect_action.visible = false
			return
		if sim.bounties.has(p):
			inspect_action.text = "Add to bounty (+%dg)" % (sim.bounty_fee - sim.bounty_overhead)
		else:
			inspect_action.text = "Post bounty (%dg)" % sim.bounty_fee
		inspect_action.visible = true
		inspect_action.disabled = sim.gold < sim.bounty_fee
		_refresh_tribute_action(p, den)
		return
	if sim.explore_bounties.has(p):
		inspect_action.text = "Add to explore bounty (+%dg)" \
			% (sim.bounty_fee - sim.bounty_overhead)
		inspect_action.visible = true
		inspect_action.disabled = sim.gold < sim.bounty_fee
		return
	if not sim.explored_at(p) and sim.can_post_explore_bounty(p):
		inspect_action.text = "Post explore bounty (%dg)" % sim.bounty_fee
		inspect_action.visible = true
		inspect_action.disabled = sim.gold < sim.bounty_fee
		return
	var work: Dictionary = sim.terrain_works.get(p, {})
	if not work.is_empty():
		var verb: String = "Draining marsh" if work.kind == "drain" \
			else "Clearing woods"
		inspect_action.text = "%s (%d/%d)" % [
			verb, int(work.progress), sim.terrain_work_ticks]
		inspect_action.visible = true
		inspect_action.disabled = true
	elif sim.can_drain_swamp(p):
		inspect_action.text = "Begin draining (%dg)" % sim.drain_cost
		inspect_action.visible = true
		inspect_action.disabled = sim.gold < sim.drain_cost
	elif sim.can_clear_forest(p):
		inspect_action.text = "Begin clearing (%dg)" % sim.clear_cost
		inspect_action.visible = true
		inspect_action.disabled = sim.gold < sim.clear_cost
	else:
		inspect_action.visible = false

func _refresh_tribute_action(p: Vector2i, den) -> void:
	# Tribute is a second, diplomatic lever on the two camps that can be
	# bought off: bandits who rob the roads and gnomes caught in the feud.
	var kind_key: String = den.get("kind", "")
	if kind_key != "bandit_camp" and kind_key != "gnome_enclave":
		return
	if not dens_reachable(p):
		return
	inspect_action2.visible = true
	if sim.tribute_active(p):
		var left: int = maxi(0, int(den.get("tribute_until", 0)) - sim.tick)
		inspect_action2.text = "Tribute holds (%d ticks)" % left
		inspect_action2.disabled = true
	else:
		inspect_action2.text = "Pay tribute (%dg)" % sim.tribute_cost
		inspect_action2.disabled = sim.gold < sim.tribute_cost

func dens_reachable(p: Vector2i) -> bool:
	# Only dens the realm can actually reach are bounty-able.
	return sim.find_path(sim.den_doorstep(p, sim.keep_pos), sim.keep_pos).size() > 0

func _on_inspect_action() -> void:
	if selected_unit != null:
		if selected_unit.kind == "hero" and selected_unit.kingdom_owned:
			sim.dismiss_hero(selected_unit)
			_refresh_world_views()
		return
	if selected_tile.x < 0:
		return
	if sim.buildings.has(selected_tile):
		sim.demolish_building(selected_tile)
	elif sim.dens.has(selected_tile):
		sim.post_bounty(selected_tile)
	elif sim.explore_bounties.has(selected_tile) \
			or not sim.explored_at(selected_tile):
		sim.post_explore_bounty(selected_tile)
	elif sim.world.get_terrain(selected_tile) == sim.world.SWAMP:
		sim.drain_swamp(selected_tile)
	elif sim.world.get_terrain(selected_tile) == sim.world.FOREST:
		sim.clear_forest(selected_tile)
	_refresh_world_views()

func _on_inspect_action2() -> void:
	if selected_tile.x < 0 or not sim.dens.has(selected_tile):
		return
	sim.pay_tribute(selected_tile)
	_refresh_world_views()

func _refresh_world_views() -> void:
	map_view.queue_redraw()
	minimap.queue_redraw()
	_refresh()
	_refresh_inspect()

func _inspect_agent(a) -> void:
	# Follow mode: the panel tracks the unit wherever it walks.
	if inspect_action2 != null:
		inspect_action2.visible = false
	selected_tile = a.tile()
	map_view.selected = selected_tile
	inspect_title.text = Descriptions.unit_title(a)
	inspect_blurb.text = Descriptions.hero_blurb(a) if a.kind == "hero" else ""
	_show_health("Health", int(a.hp), int(a.max_hp))
	if a.kind == "hero" and a.kingdom_owned:
		_show_xp(int(a.xp), sim._hero_xp_to_next(a.level))
	else:
		_hide_xp()
	inspect_status.text = Descriptions.agent_activity(a)
	if a.kind == "hero" and a.kingdom_owned:
		inspect_status.text += "\nAccuracy %d%% · melee %d" % [
			roundi(sim.hero_accuracy(a) * 100.0), sim.hero_melee_damage(a)]
	elif a.kind == "hero":
		inspect_status.text += "\nNo longer serves the realm"
	var here := _agents_here(selected_tile)
	here.erase(a)
	_show_units(here, false)
	if a.kind == "hero" and a.kingdom_owned:
		var leaving: bool = a.purpose == "leave" or a.goal == "leave" \
			or sim._removals.has(a)
		inspect_action.text = "Leaving the realm" if leaving else "Dismiss hero"
		inspect_action.visible = true
		inspect_action.disabled = leaving
	else:
		inspect_action.visible = false
		if inspect_action2 != null:
			inspect_action2.visible = false

func _show_units(here: Array, include_first: bool) -> void:
	var lines := []
	var first := 0 if include_first else 1
	for i in range(first, mini(here.size(), 4)):
		lines.append(Descriptions.agent_line(here[i]))
	inspect_units.text = "\n".join(lines)
	inspect_units.visible = inspect_units.text != ""
	inspect_blurb.visible = inspect_blurb.text != ""
	inspect_status.visible = inspect_status.text != ""
	inspect_panel.visible = true

func _refresh_inspect() -> void:
	if inspect_panel == null or not inspect_panel.visible:
		return
	if selected_unit != null:
		# A unit that leaves the sim (reaped, den cleared) closes the panel.
		if not sim.agents.has(selected_unit):
			_close_inspect()
			return
		_inspect_agent(selected_unit)
		return
	if selected_tile.x < 0:
		return
	_inspect_tile(selected_tile)

func _inspect_tile(p: Vector2i) -> void:
	var known: bool = sim.explored_at(p)
	var b = sim.buildings.get(p)
	var den = sim.dens.get(p) if known else null
	var pile_gold: int = int(sim.loot_piles.get(p, 0)) if known else 0
	var here := _agents_here(p)
	if b != null:
		here += sim.agents_inside(p)
	var workable: bool = sim.can_drain_swamp(p) or sim.can_clear_forest(p) \
		or sim.terrain_works.has(p)
	var explore_here: bool = sim.explore_bounties.has(p) \
		or sim.can_post_explore_bounty(p)
	if b == null and den == null and pile_gold <= 0 and not workable \
			and not explore_here:
		# A razed, claimed, or vanished pin: close rather than stale text.
		_close_inspect()
		return
	_fill_tile_inspect(b, den, pile_gold)
	_show_units(here, true)
	_refresh_action(p, den)

func _close_inspect() -> void:
	inspect_panel.visible = false
	_hide_health()
	_hide_xp()
	selected_tile = Vector2i(-1, -1)
	selected_unit = null
	map_view.selected = Vector2i(-1, -1)
	inspect_action.visible = false
	if inspect_action2 != null:
		inspect_action2.visible = false
	map_view.queue_redraw()

# --- Two-tap placement (mobile-friendly) ---------------------------------

func _build_placement_panel() -> void:
	placement_panel = PanelContainer.new()
	placement_panel.name = "PlacementPanel"
	placement_panel.add_theme_stylebox_override("panel", Responsive.surface(Color("151e25")))
	placement_panel.visible = false
	var body := VBoxContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	placement_label = Label.new()
	placement_label.add_theme_font_size_override("font_size", 20)
	placement_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	placement_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	placement_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	placement_confirm = Button.new()
	placement_confirm.text = "✓ Place"
	placement_confirm.custom_minimum_size = Vector2(118, 52)
	placement_confirm.add_theme_font_size_override("font_size", 22)
	placement_confirm.pressed.connect(_confirm_placement)
	var cancel := Button.new()
	cancel.text = "✕"
	cancel.custom_minimum_size = Vector2(52, 52)
	cancel.add_theme_font_size_override("font_size", 22)
	cancel.pressed.connect(_cancel_placement)
	body.add_child(placement_label)
	placement_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(placement_confirm)
	row.add_child(cancel)
	body.add_child(row)
	placement_panel.add_child(body)
	get_node("UI/Root").add_child(placement_panel)
	_layout_placement_panel()

func _layout_placement_panel() -> void:
	if placement_panel == null:
		return
	var vp := get_viewport_rect().size
	var w := minf(430.0, vp.x - 32.0)
	placement_panel.anchor_left = 0.5
	placement_panel.anchor_right = 0.5
	placement_panel.anchor_top = 1.0
	placement_panel.anchor_bottom = 1.0
	placement_panel.offset_left = -w / 2.0
	placement_panel.offset_right = w / 2.0
	placement_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var bottom := -(DOCK_HEIGHT + 6) if compact_layout else -205.0
	placement_panel.offset_top = bottom - placement_panel.get_combined_minimum_size().y
	placement_panel.offset_bottom = bottom

# --- Event log (bottom-left) ---------------------------------------------

func _build_event_log() -> void:
	# The toggle sits above the build bar; the panel is a compact card, not
	# a full-screen takeover — the map stays visible behind it.
	log_button = Button.new()
	log_button.name = "LogButton"
	log_button.text = "Log"
	log_button.toggle_mode = true
	log_button.custom_minimum_size = Vector2(110, 56)
	log_button.add_theme_font_size_override("font_size", 22)
	log_button.pressed.connect(_toggle_event_log)
	get_node("UI/Root").add_child(log_button)
	log_button.anchor_left = 0.0
	log_button.anchor_right = 0.0
	log_button.anchor_top = 1.0
	log_button.anchor_bottom = 1.0
	log_button.offset_left = 16.0
	log_button.offset_right = 126.0
	log_button.offset_top = -324.0
	log_button.offset_bottom = -268.0

	log_panel = PanelContainer.new()
	log_panel.name = "LogPanel"
	log_panel.add_theme_stylebox_override("panel", Responsive.surface(Color("151e25")))
	log_panel.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "Event Log"
	title.add_theme_font_size_override("font_size", 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var close := Button.new()
	close.text = "X"
	close.custom_minimum_size = Vector2(48, 48)
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(_close_event_log)
	top.add_child(title)
	top.add_child(close)
	log_text = RichTextLabel.new()
	log_text.bbcode_enabled = true
	log_text.scroll_active = false
	log_text.fit_content = true
	log_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_text.add_theme_font_size_override("normal_font_size", 18)
	log_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_scroll = Responsive.scroll_body()
	log_scroll.add_child(log_text)
	vb.add_child(top)
	vb.add_child(log_scroll)
	log_panel.add_child(vb)
	get_node("UI/Root").add_child(log_panel)
	_layout_event_log()

func _layout_event_log() -> void:
	if log_panel == null:
		return
	var vp := get_viewport_rect().size
	if compact_layout:
		_center_card(log_panel, 530, 370)
		return
	var w := minf(460.0, vp.x - 32.0)
	var h := minf(340.0, vp.y - 280.0)
	log_panel.anchor_left = 0.0
	log_panel.anchor_right = 0.0
	log_panel.anchor_top = 1.0
	log_panel.anchor_bottom = 1.0
	log_panel.offset_left = 16.0
	log_panel.offset_right = 16.0 + w
	log_panel.offset_bottom = -264.0
	log_panel.offset_top = -264.0 - h

func _toggle_event_log() -> void:
	if log_panel.visible:
		_close_event_log()
		return
	_close_mobile_overlays()
	_close_manual()
	_close_hero_roster()
	log_panel.visible = true
	_sync_log_buttons()
	_rebuild_event_log()

func _close_event_log() -> void:
	if log_panel == null:
		return
	log_panel.visible = false
	_sync_log_buttons()

func _sync_log_buttons() -> void:
	log_button.visible = not compact_layout and placement_tile.x < 0
	log_button.set_pressed_no_signal(log_panel.visible)
	mobile_log_button.set_pressed_no_signal(log_panel.visible)

func _rebuild_event_log() -> void:
	# Open fresh from the sim's scrollback (old entries may already have
	# rotated out of the ring while the panel was shut).
	log_text.clear()
	log_last_id = 0
	log_scroll.scroll_vertical = 0
	if sim.event_log.is_empty():
		log_text.append_text("[color=#8f8f8f]Nothing has happened yet.[/color]")
	else:
		_refresh_event_log()

func _refresh_event_log() -> void:
	if log_panel == null or not log_panel.visible:
		return
	var bar := log_scroll.get_v_scroll_bar()
	var follow := log_last_id == 0 or bar.value + bar.page >= bar.max_value - 8
	var appended := false
	# First real entry after an empty open replaces the placeholder line.
	if log_last_id == 0 and not sim.event_log.is_empty():
		log_text.clear()
	# Entries carry monotonic ids, so appending is cheap and stays correct
	# when the ring buffer drops old messages.
	for e in sim.event_log:
		if int(e.id) <= log_last_id:
			continue
		log_text.append_text("[color=#8f8f8f]%d[/color]  %s\n" % [int(e.tick), e.text])
		log_last_id = int(e.id)
		appended = true
	if appended and follow:
		_scroll_log_to_end.call_deferred()

func _scroll_log_to_end() -> void:
	await get_tree().process_frame
	log_scroll.scroll_vertical = int(log_scroll.get_v_scroll_bar().max_value)

# --- Hero roster -----------------------------------------------------------

func _build_hero_roster() -> void:
	hero_roster_panel = PanelContainer.new()
	hero_roster_panel.name = "HeroRosterPanel"
	hero_roster_panel.add_theme_stylebox_override("panel", Responsive.surface(Color("151e25")))
	hero_roster_panel.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "Hero Roster"
	title.add_theme_font_size_override("font_size", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var close := Button.new()
	close.text = "X"
	close.custom_minimum_size = Vector2(48, 48)
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(_close_hero_roster)
	top.add_child(title)
	top.add_child(close)
	var scroll := Responsive.scroll_body()
	hero_roster_list = VBoxContainer.new()
	hero_roster_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_roster_list.add_theme_constant_override("separation", 6)
	scroll.add_child(hero_roster_list)
	vb.add_child(top)
	vb.add_child(scroll)
	hero_roster_panel.add_child(vb)
	get_node("UI/Root").add_child(hero_roster_panel)
	_layout_hero_roster()

func _layout_hero_roster() -> void:
	if hero_roster_panel == null:
		return
	var vp := get_viewport_rect().size
	var w := minf(560.0, vp.x - 32.0)
	var h := minf(430.0, maxf(220.0, vp.y - 160.0))
	hero_roster_panel.anchor_left = 0.5
	hero_roster_panel.anchor_right = 0.5
	hero_roster_panel.anchor_top = 0.5
	hero_roster_panel.anchor_bottom = 0.5
	hero_roster_panel.offset_left = -w / 2.0
	hero_roster_panel.offset_right = w / 2.0
	hero_roster_panel.offset_top = -h / 2.0
	hero_roster_panel.offset_bottom = h / 2.0

func _toggle_hero_roster() -> void:
	if hero_roster_panel.visible:
		_close_hero_roster()
		return
	_close_mobile_overlays()
	_close_manual()
	_close_inspect()
	_close_event_log()
	hero_roster_panel.visible = true
	_refresh_hero_roster()

func _close_hero_roster() -> void:
	if hero_roster_panel == null:
		return
	hero_roster_panel.visible = false

func _refresh_hero_roster() -> void:
	if hero_roster_panel == null or not hero_roster_panel.visible:
		return
	var roster: Array = sim.hero_roster()
	var history: Array = sim.hero_history
	var parts := []
	for a in roster:
		parts.append(str(a.get_instance_id()))
	parts.append("|")
	for record in history:
		parts.append("%s:%d:%d:%s" % [
			record.get("class", ""), int(record.get("level", 1)),
			int(record.get("tick", 0)), record.get("cause", ""),
		])
	var signature := ";".join(parts)
	if signature != hero_roster_signature:
		hero_roster_signature = signature
		_rebuild_hero_roster(roster, history)
	for i in roster.size():
		var row := hero_roster_list.get_child(i) as Button
		if row != null:
			row.text = _hero_roster_line(roster[i])

func _rebuild_hero_roster(roster: Array, history: Array) -> void:
	for child in hero_roster_list.get_children():
		hero_roster_list.remove_child(child)
		child.queue_free()
	if roster.is_empty():
		var empty := Label.new()
		empty.text = "No heroes serve the realm yet."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_size_override("font_size", 20)
		empty.add_theme_color_override("font_color", Color(0.56, 0.56, 0.56))
		hero_roster_list.add_child(empty)
	for a in roster:
		var row := Button.new()
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.custom_minimum_size.y = 48
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_theme_font_size_override("font_size", 20)
		row.text = _hero_roster_line(a)
		row.pressed.connect(_on_roster_hero_pressed.bind(a))
		hero_roster_list.add_child(row)
	if not history.is_empty():
		var header := Label.new()
		header.text = "Recently departed"
		header.add_theme_font_size_override("font_size", 18)
		header.add_theme_color_override("font_color", Color(0.72, 0.68, 0.56))
		hero_roster_list.add_child(header)
		for record in history:
			var line := Label.new()
			line.text = _hero_history_line(record)
			line.add_theme_font_size_override("font_size", 18)
			line.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62))
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hero_roster_list.add_child(line)
	if compact_layout:
		Responsive.scale_controls(hero_roster_list, Responsive.MOBILE_DENSITY)

func _hero_roster_line(a) -> String:
	return "%s — %s" % [Descriptions.unit_title(a), Descriptions.agent_activity(a)]

func _hero_history_line(record: Dictionary) -> String:
	return "%s — %s" % [Descriptions.hero_history_title(record),
		Descriptions.hero_history_status(record)]

func _on_roster_hero_pressed(a) -> void:
	if not sim.agents.has(a):
		return
	_close_hero_roster()
	selected_unit = a
	_inspect_agent(a)
	map_view.queue_redraw()

# --- Player manual (bottom-right book) ------------------------------------

func _build_manual() -> void:
	manual_button = ManualButtonC.new()
	manual_button.name = "ManualButton"
	manual_button.pressed.connect(_toggle_manual)
	get_node("UI/Root").add_child(manual_button)
	manual_button.anchor_left = 1.0
	manual_button.anchor_right = 1.0
	manual_button.anchor_top = 1.0
	manual_button.anchor_bottom = 1.0
	manual_button.offset_left = -72.0
	manual_button.offset_right = -12.0
	manual_button.offset_top = -68.0
	manual_button.offset_bottom = -12.0

	manual_panel = PanelContainer.new()
	manual_panel.name = "ManualPanel"
	manual_panel.add_theme_stylebox_override("panel", Responsive.surface(Color("151e25")))
	manual_panel.visible = false
	manual_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "Player Manual"
	title.add_theme_font_size_override("font_size", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var close := Button.new()
	close.text = "X"
	close.custom_minimum_size = Vector2(48, 48)
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(_close_manual)
	top.add_child(title)
	top.add_child(close)
	manual_text = RichTextLabel.new()
	manual_text.bbcode_enabled = true
	manual_text.scroll_active = false
	manual_text.fit_content = true
	manual_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for font_size in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size"]:
		manual_text.add_theme_font_size_override(font_size, 18)
	manual_text.add_theme_constant_override("line_separation", 5)
	manual_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	manual_scroll = Responsive.scroll_body()
	manual_scroll.add_child(manual_text)
	manual_text.text = ManualC.to_bbcode(ManualC.load_markdown())
	vb.add_child(top)
	vb.add_child(manual_scroll)
	manual_panel.add_child(vb)
	get_node("UI/Root").add_child(manual_panel)
	_layout_manual_panel()

func _layout_manual_panel() -> void:
	if manual_panel == null:
		return
	var vp := get_viewport_rect().size
	var w := maxf(240.0, minf(1400.0, vp.x * 0.90))
	var h := maxf(220.0, minf(1000.0, vp.y * 0.90))
	manual_panel.anchor_left = 0.5
	manual_panel.anchor_right = 0.5
	manual_panel.anchor_top = 0.5
	manual_panel.anchor_bottom = 0.5
	manual_panel.offset_left = -w / 2.0
	manual_panel.offset_right = w / 2.0
	manual_panel.offset_top = -h / 2.0
	manual_panel.offset_bottom = h / 2.0

func _toggle_manual() -> void:
	if manual_panel.visible:
		_close_manual()
		return
	_close_mobile_overlays()
	_close_event_log()
	_close_hero_roster()
	manual_panel.visible = true
	manual_button.set_pressed_no_signal(true)
	manual_scroll.scroll_vertical = 0

func _close_manual() -> void:
	if manual_panel == null:
		return
	manual_panel.visible = false
	manual_button.set_pressed_no_signal(false)

# --- Dev tools: sim speed (1-3x), fog of war toggle --------------------------

func _build_minimap() -> void:
	minimap = MinimapC.new()
	minimap.name = "Minimap"
	get_node("UI/Root").add_child(minimap)
	hud.move_child(minimap, 0)
	minimap.setup(sim.world, sim, map_view)
	minimap.tile_jump.connect(_on_minimap_jump)
	_layout_minimap()

func _layout_minimap() -> void:
	# Keep the mobile map away from the dock, placement card and inspector.
	minimap.fit_to(Vector2(250, 185), 0.5 if compact_layout else 1.0)
	minimap.visible = not compact_layout or mobile_minimap_shown
	var h: float = minimap.custom_minimum_size.y
	if compact_layout:
		var x := get_viewport_rect().size.x - minimap.custom_minimum_size.x - 8
		_place_rect(minimap, Rect2(Vector2(x, MOBILE_RIBBON_HEIGHT + 6), minimap.custom_minimum_size))
		return
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.anchor_top = 1.0
	minimap.anchor_bottom = 1.0
	minimap.offset_left = -minimap.custom_minimum_size.x - 84.0
	minimap.offset_right = -84.0
	minimap.offset_top = -h - 12.0
	minimap.offset_bottom = -12.0

func _on_minimap_jump(p: Vector2i) -> void:
	map_view.center_on(p)
	map_view.queue_redraw()
	minimap.queue_redraw()

func _build_speed_panel() -> void:
	speed_panel = PanelContainer.new()
	speed_panel.name = "SpeedPanel"
	speed_panel.add_theme_stylebox_override("panel", Responsive.surface(Color("151e25")))
	speed_panel.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	speed_label = Label.new()
	speed_label.add_theme_font_size_override("font_size", 18)
	speed_label.text = "Sim speed"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for s in SPEEDS:
		var b := Button.new()
		b.text = "%sx" % str(s)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(48, 48)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(_set_speed.bind(s))
		row.add_child(b)
		speed_buttons[s] = b
	# Fog of war can be switched off here to troubleshoot the map view.
	fog_check = CheckButton.new()
	fog_check.text = "Fog of war"
	fog_check.custom_minimum_size.y = 48
	fog_check.button_pressed = sim.fog_enabled
	fog_check.add_theme_font_size_override("font_size", 18)
	fog_check.toggled.connect(_set_fog)
	lair_counts_label = Label.new()
	lair_counts_label.add_theme_font_size_override("font_size", 14)
	lair_counts_label.text = "Lairs: (none)"
	vb.add_child(speed_label)
	vb.add_child(row)
	vb.add_child(fog_check)
	vb.add_child(lair_counts_label)
	var scroll := Responsive.scroll_body()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vb)
	speed_panel.add_child(scroll)
	get_node("UI/Root").add_child(speed_panel)
	_mark_speed_buttons()
	dev_button.pressed.connect(_on_dev_pressed)

func _layout_speed_panel() -> void:
	var view := get_viewport_rect().size
	if compact_layout:
		var h := minf(250, view.y - DOCK_HEIGHT - MOBILE_RIBBON_HEIGHT - 10)
		_place_rect(speed_panel, Rect2(view.x - 226, MOBILE_RIBBON_HEIGHT + 4, 220, h))
	else:
		_place_rect(speed_panel, Rect2(view.x - 296, 72, 280, 290))

func _set_fog(on: bool) -> void:
	sim.set_fog_enabled(on)
	map_view.queue_redraw()
	minimap.queue_redraw()

func _on_dev_pressed() -> void:
	var opening := not speed_panel.visible
	if opening:
		_close_mobile_overlays()
	speed_panel.visible = opening
	fog_check.set_pressed_no_signal(sim.fog_enabled)
	_mark_speed_buttons()

func _set_speed(s: float) -> void:
	sim_speed = s
	tick_timer.wait_time = 1.0 / s
	tick_timer.start()
	map_view.set_tick_length(1.0 / s)
	speed_label.text = "Sim speed  ·  now %sx" % str(s)
	_mark_speed_buttons()

func _refresh_lair_counts() -> void:
	if lair_counts_label == null:
		return
	var counts := {}
	for p in sim.dens:
		var k: String = str(sim.dens[p].get("kind", "unknown"))
		counts[k] = int(counts.get(k, 0)) + 1
	var parts := []
	for k in counts:
		parts.append("%s %d" % [k, counts[k]])
	parts.sort()
	lair_counts_label.text = "Lairs (%d)\n%s" % [sim.dens.size(), "\n".join(parts)]
	lair_counts_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _mark_speed_buttons() -> void:
	for s in speed_buttons:
		speed_buttons[s].set_pressed_no_signal(is_equal_approx(s, sim_speed))
