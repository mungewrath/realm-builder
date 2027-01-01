extends SceneTree

# Main menu tests: initial menu, navigation to settings and back, new game,
# and loading a saved realm from the menu.

const SaveC = preload("res://scripts/game_save.gd")
const SettingsC = preload("res://scripts/game_settings.gd")
const WorldC = preload("res://scripts/world.gd")
const KingdomC = preload("res://scripts/kingdom.gd")

const SAVE_TMP := "user://_menu_test_game.cfg"
const SETTINGS_TMP := "user://_menu_test_settings.cfg"
const NO_SHIPPED := "res://__menu_test_missing__.cfg"

var failed := false

func _initialize() -> void:
	_cleanup()
	await _test_menu_flow()
	await _test_menu_load()
	await _test_roll_menu()
	print("RESULT: %s" % ["PASS" if not failed else "FAIL"])
	_cleanup()
	quit(1 if failed else 0)

func _fail(msg: String) -> void:
	failed = true
	print("FAIL: " + msg)

func _cleanup() -> void:
	var da = DirAccess.open("user://")
	if da != null:
		da.remove("_menu_test_game.cfg")
		da.remove("_menu_test_settings.cfg")

func _spawn_main(save_path: String) -> Node:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main = packed.instantiate()
	main.save_manager = SaveC.new(save_path, false)
	root.add_child(main)
	await process_frame
	return main

func _test_menu_flow() -> void:
	var main = await _spawn_main(SAVE_TMP)
	if not main.main_menu.visible:
		_fail("initial main menu is not visible")
	if main.settings_screen.visible:
		_fail("settings screen visible before opening it")
	if main.get_node("UI/Root").visible:
		_fail("game HUD visible on the main menu")
	if not main.menu_load_button.disabled:
		_fail("Load Game enabled with no save")
	if main.menu_new_button.text != "New Game" \
			or main.menu_load_button.text != "Load Game" \
			or main.menu_settings_button.text != "Game Settings":
		_fail("menu button labels are wrong")
	# Game Settings opens the tuning screen; Back to Menu returns.
	main.menu_settings_button.emit_signal("pressed")
	if main.main_menu.visible or not main.settings_screen.visible:
		_fail("Game Settings did not open the settings screen")
	if main.settings_screen._start_button.text != "Back to Menu":
		_fail("pre-game settings button is not Back to Menu")
	if main.settings_screen._load_button.visible:
		_fail("pre-game settings shows a redundant Load button")
	main.settings_screen._push("start_gold", 987)
	main.settings_screen._start_button.emit_signal("pressed")
	if not main.main_menu.visible or main.settings_screen.visible:
		_fail("Back to Menu did not return to the main menu")
	# New Game opens the mode picker before starting a realm.
	main.menu_new_button.emit_signal("pressed")
	if main.game_started or not main.mode_actions.visible or main.menu_actions.visible:
		_fail("New Game did not open the mode picker")
	main.mode_actions.get_child(2).pressed.emit()
	if not main.menu_actions.visible or main.mode_actions.visible:
		_fail("Back did not close the mode picker")
	main.menu_new_button.pressed.emit()
	main.menu_standard_button.pressed.emit()
	if not main.game_started:
		_fail("New Game did not start the realm")
	if main.main_menu.visible:
		_fail("main menu stayed visible after New Game")
	if main.settings_screen.visible:
		_fail("settings stayed visible after New Game")
	if not main.map_view.visible or not main.get_node("UI/Root").visible:
		_fail("game view/HUD not shown after New Game")
	if main.sim.gold != 987:
		_fail("New Game did not use settings changed from the menu: %d" % main.sim.gold)
	if main.tick_timer.is_stopped():
		_fail("tick timer not started by New Game")
	if not main.sim.challenge.is_empty() or main.challenge_panel.visible:
		_fail("standard playtesting should not have a rolled challenge")
	await _test_mobile_layout(main)
	main.queue_free()
	await process_frame

func _test_roll_menu() -> void:
	var main = await _spawn_main(SAVE_TMP)
	main.menu_new_button.pressed.emit()
	main.menu_roll_button.pressed.emit()
	if not main.game_started or main.sim.challenge.is_empty() or not main.challenge_dialog.visible:
		_fail("Roll the Bones did not start with a visible briefing")
	else:
		var tick: int = main.sim.tick
		main._on_tick()
		if main.sim.tick != tick:
			_fail("the briefing should pause the simulation")
		main.challenge_dialog.hide()
		main.challenge_button.pressed.emit()
		if not main.challenge_dialog.visible or not main.challenge_dialog.dialog_text.contains("Banned:"):
			_fail("the Goal button did not reopen the briefing")
		if not main._save_now() or not main._load_game() or main.sim.challenge.is_empty() \
				or not main.challenge_panel.visible:
			_fail("loading a rolled save did not restore its Goal button")
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		root.content_scale_size = Vector2i(320, 568)
		await process_frame
		await process_frame
		var meter: Rect2 = main.challenge_panel.get_global_rect()
		if meter.position.y < main.compact_hud.get_global_rect().end.y \
				or meter.intersects(main.minimap.get_global_rect()):
			_fail("mobile objective meter overlaps the ribbon or minimap")
		if main.challenge_bar.max_value != main.sim.challenge.goal.target:
			_fail("progress bar did not use the rolled objective target")
		if main.challenge_toggle.get_parent() != main.minimap_button.get_parent():
			_fail("goal and minimap toggles should share the top ribbon")
		main.challenge_toggle.pressed.emit()
		await process_frame
		if main.challenge_panel.visible or not main.challenge_toggle.is_visible_in_tree():
			_fail("collapsing the objective meter should hide the panel and keep the ribbon toggle")
		main.challenge_toggle.pressed.emit()
		if not main.challenge_bar.is_visible_in_tree():
			_fail("objective meter did not expand")
		var old_realm = main.sim
		main.gear_button.pressed.emit()
		if not main.gear_new_button.is_visible_in_tree():
			_fail("gear menu is missing New Game")
		main.gear_new_button.pressed.emit()
		if not main.main_menu.visible or not main.mode_actions.visible or main.gear_menu.visible:
			_fail("gear New Game did not open the mode picker")
		main.mode_actions.get_child(2).pressed.emit()
		if main.main_menu.visible or main.sim != old_realm:
			_fail("Back did not return to the current realm")
		main.gear_button.pressed.emit()
		main.gear_new_button.pressed.emit()
		main.menu_standard_button.pressed.emit()
		if main.sim == old_realm or not main.sim.challenge.is_empty() or main.main_menu.visible:
			_fail("choosing a mode from the gear menu did not start a fresh realm")
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	main.queue_free()
	await process_frame

func _test_mobile_layout(main: Node) -> void:
	# Drive real Control layout in CSS-sized coordinates, as seen by the game
	# after the web root has converted its backing pixels.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	var mobile_map_size := Vector2.ZERO
	for view in [Vector2i(320, 568), Vector2i(568, 320), Vector2i(1280, 720)]:
		root.content_scale_size = view
		await process_frame
		await process_frame
		var bounds := Rect2(Vector2.ZERO, Vector2(view)).grow(1)
		if view.x < 1000:
			if not main.mobile_dock.visible or not bounds.encloses(main.mobile_dock.get_global_rect()):
				_fail("dock not entirely visible at %s" % str(view))
			var dock_labels: Array[String] = []
			for button in main.dock_row.get_children():
				dock_labels.append(button.text)
				if button.size.x < 24 or not is_equal_approx(button.size.y, 24):
					_fail("%s did not fit the 24px mobile row at %s" % [button.text, view])
			if dock_labels != ["Build", "Heroes", "Log", "Guide"] or main.mobile_dock.size.y > 35:
				_fail("mobile dock is not a single row of core actions")
			mobile_map_size = main.minimap.size
			if not main.minimap.visible or not bounds.encloses(main.minimap.get_global_rect()) \
					or absf(main.minimap.get_global_rect().end.x - (view.x - 8)) > 1:
				_fail("minimap should be visible and fit on mobile")
			if main.compact_hud.get_global_rect().intersects(main.minimap.get_global_rect()):
				_fail("the status ribbon overlaps the minimap at %s" % str(view))
			main.minimap_button.pressed.emit()
			if main.minimap.visible:
				_fail("minimap button did not hide the map")
			main.minimap_button.pressed.emit()
			main._on_minimap_jump(main.sim.keep_pos)
			if not main.minimap.visible:
				_fail("minimap disappeared after a jump")
			main._inspect(main.sim.keep_pos)
			await process_frame
			var inspector: Rect2 = main.inspect_panel.get_global_rect()
			if not main.inspect_panel.visible or inspector.size.y < 225 or inspector.size.y > 234 \
					or inspector.intersects(main.minimap.get_global_rect()) \
					or inspector.intersects(main.mobile_dock.get_global_rect()):
				_fail("enlarged mobile inspector did not fit at %s: %s" % [view, inspector])
			main.mobile_build_button.pressed.emit()
			await process_frame
			if not main.build_sheet.visible or not bounds.encloses(main.build_sheet.get_global_rect()):
				_fail("build list not entirely visible at %s" % str(view))
			main.farm_button.pressed.emit()
			if main.build_sheet.visible or main.build_mode != "farm":
				_fail("mobile build choice did not dismiss the list and arm placement")
			main._cancel_placement()
			if main.log_button.visible or not main.mobile_log_button.is_visible_in_tree():
				_fail("clearing placement should leave only the dock Log visible on mobile")
			main.gear_button.pressed.emit()
			await process_frame
			var tools: Node = main.gear_menu.get_child(0)
			if not main.gear_menu.visible or not bounds.encloses(main.gear_menu.get_global_rect()):
				_fail("gear did not open a visible tools menu")
			if main.gear_load_button.disabled == main.save_manager.has_save():
				_fail("gear Load availability does not match the save slot")
			var saved_gold: int = main.sim.gold
			tools.get_child(2).pressed.emit() # Save
			main.sim.gold += 1
			main.gear_load_button.pressed.emit()
			if main.sim.gold != saved_gold:
				_fail("gear Save/Load did not restore the saved realm")
			tools.get_child(1).pressed.emit() # Dev
			if not main.speed_panel.visible or main.gear_menu.visible:
				_fail("Dev should open from the gear menu")
			main.gear_button.pressed.emit() # Close Dev
			main.gear_button.pressed.emit() # Reopen tools
			tools.get_child(0).pressed.emit() # Tune
			if not main.settings_screen.visible or main.gear_menu.visible:
				_fail("Tune should open from the gear menu")
			if main.settings_screen._start_button.custom_minimum_size.y != 24 \
					or main.settings_screen._start_button.get_theme_font_size("font_size") != 9:
				_fail("settings controls did not switch to compact sizing")
			if main.settings_screen._save_button.visible or main.settings_screen._load_button.visible:
				_fail("Save and Load should only be in the gear menu on mobile")
			main.settings_screen.show_section("start")
			main.settings_screen._open_editor("map_scale")
			await process_frame
			await process_frame
			if not bounds.encloses(main.settings_screen._editor_card.get_global_rect()):
				_fail("number editor not entirely visible at %s" % str(view))
			main.settings_screen._close_editor()
			main.settings_screen.hide()
		else:
			if main.mobile_dock.visible or main.build_bar.get_parent() != main.hud or not main.log_button.visible:
				_fail("returning to desktop did not restore the desktop HUD")
			if not main.minimap.size.is_equal_approx(mobile_map_size * 2.0):
				_fail("mobile minimap is not half the desktop size")
			if main.farm_button.custom_minimum_size.y != 52 \
					or main.farm_button.get_theme_font_size("font_size") != 20:
				_fail("returning to desktop did not restore the building button size")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED

func _test_menu_load() -> void:
	var s = SettingsC.new(SETTINGS_TMP, NO_SHIPPED, false)
	var W = WorldC.new()
	W.configure(1, 48, 32)
	W.generate(99)
	var sim = KingdomC.new()
	s.apply_to(sim, W, true)
	sim.attach_world(W)
	sim.gold = 321
	sim.tick = 12
	var save = SaveC.new(SAVE_TMP, false)
	if save.save_game(sim, W) != OK:
		_fail("could not prepare save for menu load test")
		return
	var main = await _spawn_main(SAVE_TMP)
	if main.menu_load_button.disabled:
		_fail("Load Game disabled even though a save exists")
	main.menu_load_button.emit_signal("pressed")
	if not main.game_started:
		_fail("Load Game did not load the realm")
	if main.main_menu.visible:
		_fail("main menu stayed visible after Load Game")
	if main.sim.gold != 321 or main.sim.tick != 12:
		_fail("Load Game restored wrong state: gold=%d tick=%d" % [
			main.sim.gold, main.sim.tick])
	main.queue_free()
	await process_frame
