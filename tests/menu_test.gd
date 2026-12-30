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
	# New Game starts immediately and hides the menu.
	main.menu_new_button.emit_signal("pressed")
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
	main.queue_free()
	await process_frame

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
