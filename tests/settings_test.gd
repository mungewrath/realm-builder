extends SceneTree

# Settings registry tests: schema integrity against the live code defaults,
# layered persistence (code < shipped < user), export/import round-trip,
# pre-game and live application to the sim/world, and screen construction.

var failed := false

const USER_TMP := "user://_settings_test_user.cfg"
const SHIPPED_TMP := "user://_settings_test_shipped.cfg"
const NO_SHIPPED := "res://__settings_test_missing__.cfg"

func _initialize() -> void:
	await process_frame
	_test_schema()
	_test_defaults_match_code()
	_test_layers_and_persistence()
	_test_import_export()
	_test_clamping()
	_test_apply_pregame()
	_test_apply_live()
	_test_screen_builds()
	_test_shipped_file()
	print("RESULT: %s" % ["PASS" if not failed else "FAIL"])
	_cleanup()
	quit(1 if failed else 0)

func _fail(msg: String) -> void:
	failed = true
	print("FAIL: " + msg)

func _cleanup() -> void:
	var da = DirAccess.open("user://")
	if da != null:
		da.remove("_settings_test_user.cfg")
		da.remove("_settings_test_shipped.cfg")
		da.remove("_export_tmp.cfg")

func _settings(user_path: String = USER_TMP, shipped_path: String = NO_SHIPPED):
	return load("res://scripts/game_settings.gd").new(user_path, shipped_path, false)

func _has_prop(obj: Object, prop: String) -> bool:
	for p in obj.get_property_list():
		if String(p.name) == prop:
			return true
	return false

func _close(a, b) -> bool:
	if a is float or b is float:
		return is_equal_approx(float(a), float(b))
	return a == b

func _test_schema() -> void:
	var s = _settings()
	if s.schema.size() < 300:
		_fail("schema too small: %d entries" % s.schema.size())
	var expected_sections := ["start", "economy", "halls", "heroes", "combat",
		"weather", "factions", "vision"]
	if s.sections != expected_sections:
		_fail("sections changed: %s" % str(s.sections))
	var seen := {}
	for e in s.schema:
		var key: String = e.key
		if seen.has(key):
			_fail("duplicate setting key: " + key)
		seen[key] = true
		if not ["int", "float", "bool"].has(e.kind):
			_fail("bad kind for %s: %s" % [key, e.kind])
		var d: float = float(e.default) if e.kind != "bool" else (1.0 if e.default else 0.0)
		if d < float(e.min) or d > float(e.max):
			_fail("default out of range for %s: %s" % [key, str(e.default)])
		if not s.values.has(key):
			_fail("no effective value for " + key)

func _test_defaults_match_code() -> void:
	var s = _settings()
	var K = load("res://scripts/kingdom.gd")
	var kingdom = K.new()
	var world = load("res://scripts/world.gd").new()
	var world_keys := ["map_scale", "base_size_x", "base_size_y", "forest_blobs",
		"forest_blob_size", "swamp_blobs", "swamp_blob_size", "mountain_blobs",
		"mountain_blob_size", "mountain_blob_radius"]
	for e in s.schema:
		var key: String = e.key
		if key.contains(".") or key == "world_seed":
			continue
		if world_keys.has(key):
			if not _close(world.get(key), e.default):
				_fail("world default drift for %s: schema %s code %s" % [
					key, str(e.default), str(world.get(key))])
			continue
		if _has_prop(kingdom, key):
			if not _close(kingdom.get(key), e.default):
				_fail("kingdom default drift for %s: schema %s code %s" % [
					key, str(e.default), str(kingdom.get(key))])
	# Table rows spot-checked against the script-level const tables.
	var checks := {
		"build_cost.farm": K.BUILD_COSTS.farm,
		"build_cost.wizard_tower": K.BUILD_COSTS.wizard_tower,
		"building_health.castle": K.BUILDING_HEALTH.castle,
		"building_size.tavern.x": K.BUILDING_SIZES.tavern.x,
		"building_size.tavern.y": K.BUILDING_SIZES.tavern.y,
		"build_tax.market.rate": K.BUILD_TAX.market.rate,
		"build_tax.house.cap": K.BUILD_TAX.house.cap,
		"hero_hp.rogue": K.HERO_CLASSES.rogue.hp,
		"hero_weight.ranger.explore": K.HERO_CLASSES.ranger.weights.explore,
		"creature_stats.wolf.hp": K.CREATURE_STATS.wolf.hp,
		"creature_stats.wolf.speed": K.CREATURE_STATS.wolf.speed,
		"faction_tension.kobolds|gnomes": K.FACTION_BASE_TENSION["kobolds|gnomes"],
		"hero_activity_xp.explore": K.HERO_ACTIVITY_XP.explore,
		"wild_weight.rabbit_warren": kingdom.wild_spawn_weights.rabbit_warren,
		"start_gold": K.START_GOLD,
		"agent_speed": load("res://scripts/agents.gd").SPEED,
	}
	for key in checks:
		if not _close(s.get_value(key), checks[key]):
			_fail("table default drift for %s: schema %s code %s" % [
				key, str(s.get_value(key)), str(checks[key])])

func _test_layers_and_persistence() -> void:
	_cleanup()
	# Shipped layer: export a file whose start gold is tweaked.
	var maker = _settings(USER_TMP, NO_SHIPPED)
	maker.set_value("start_gold", 777)
	if maker.save_export(SHIPPED_TMP) != OK:
		_fail("temp shipped export failed")
		return
	var s1 = _settings(USER_TMP, SHIPPED_TMP)
	if int(s1.get_value("start_gold")) != 777:
		_fail("shipped layer not applied: %s" % str(s1.get_value("start_gold")))
	# User layer wins over shipped, and persists across instances.
	s1.set_value("build_cost.farm", 99)
	if s1.save_user() != OK:
		_fail("user save failed")
	s1.set_value("build_cost.farm", 30) # in-memory only after save
	var s2 = _settings(USER_TMP, SHIPPED_TMP)
	if int(s2.get_value("build_cost.farm")) != 99:
		_fail("user layer did not persist: %s" % str(s2.get_value("build_cost.farm")))
	if int(s2.get_value("start_gold")) != 777:
		_fail("shipped layer lost under user layer")
	# Resetting the user layer falls back to shipped, not code.
	s2.reset_user()
	if int(s2.get_value("build_cost.farm")) != 30:
		_fail("reset did not restore shipped farm cost")
	if int(s2.get_value("start_gold")) != 777:
		_fail("reset dropped the shipped layer")

func _test_import_export() -> void:
	var s = _settings()
	s.set_value("hero_xp_per_level", 25)
	s.set_value("fog_enabled", false)
	var text: String = s.export_text()
	var other = _settings()
	var n: int = other.import_text(text)
	if n != s.schema.size():
		_fail("export/import count %d != schema %d" % [n, s.schema.size()])
	if int(other.get_value("hero_xp_per_level")) != 25:
		_fail("imported XP level wrong")
	if other.get_value("fog_enabled") != false:
		_fail("imported fog toggle wrong")
	if other.import_text("not a settings file at all\n") != 0:
		_fail("garbage import should find nothing")

func _test_clamping() -> void:
	var s = _settings()
	if not s.set_value("start_gold", -50):
		_fail("negative gold rejected instead of clamped")
	if int(s.get_value("start_gold")) != 0:
		_fail("gold not clamped to min: %s" % str(s.get_value("start_gold")))
	var before = s.get_value("fog_enabled")
	if s.set_value("fog_enabled", "yes"):
		_fail("string accepted for a bool setting")
	if s.get_value("fog_enabled") != before:
		_fail("bool setting changed by rejected value")
	if s.set_value("no_such_key", 1):
		_fail("unknown key accepted")

func _test_apply_pregame() -> void:
	var s = _settings()
	s.set_value("start_gold", 1234)
	s.set_value("start_pop", 9)
	s.set_value("build_cost.farm", 99)
	s.set_value("hero_hp.rogue", 20)
	s.set_value("map_scale", 1)
	var W = load("res://scripts/world.gd").new()
	var sim = load("res://scripts/kingdom.gd").new()
	s.apply_to(sim, W, false)
	if W.size_x != 48 or W.size_y != 32:
		_fail("pre-game map scale not applied: %dx%d" % [W.size_x, W.size_y])
	if W.forest_blobs != 9:
		_fail("blob counts not derived from new scale: %d" % W.forest_blobs)
	W.generate(11)
	sim.seed_starting_buildings = false
	sim.attach_world(W)
	sim.set_fog_enabled(false)
	if sim.gold != 1234 or sim.pop != 9 or sim.pop_cap != 9:
		_fail("start overrides not consumed: gold %d pop %d/%d" % [
			sim.gold, sim.pop, sim.pop_cap])
	if sim.build_cost("farm") != 99:
		_fail("build cost override not live: %d" % sim.build_cost("farm"))
	if int(sim.hero_classes.rogue.hp) != 20:
		_fail("hero hp override not applied")
	sim.gold = 500
	var spot := Vector2i(-1, -1)
	for y in range(3, W.size_y - 3):
		for x in range(3, W.size_x - 3):
			var p := Vector2i(x, y)
			if sim.can_build_at(p):
				spot = p
				break
		if spot.x >= 0:
			break
	if spot.x < 0 or not sim.build_at("farm", spot):
		_fail("farm refused after cost override")
	elif sim.gold != 401:
		_fail("farm charged wrong price: gold %d" % sim.gold)

func _test_apply_live() -> void:
	var s = _settings()
	var W = load("res://scripts/world.gd").new()
	W.generate(21)
	var sim = load("res://scripts/kingdom.gd").new()
	sim.seed_starting_buildings = false
	sim.wild_ecology = false
	s.apply_to(sim, W, false)
	sim.attach_world(W)
	sim.set_fog_enabled(false)
	s.set_value("keep_trickle", 42)
	s.set_value("map_scale", 1)
	s.set_value("fog_enabled", true)
	s.apply_to(sim, W, true)
	if int(sim.keep_trickle) != 42:
		_fail("live trickle not applied")
	if W.size_x != 144:
		_fail("live map scale resized a running world: %d" % W.size_x)
	if not sim.fog_enabled:
		_fail("live fog toggle not applied through set_fog_enabled")

func _test_screen_builds() -> void:
	var s = _settings()
	var screen = load("res://scripts/settings_screen.gd").new()
	root.add_child(screen)
	screen._force_compact = 0
	screen.setup(s, false)
	if screen._rows.size() != s.schema.size():
		_fail("screen rows %d != schema %d" % [screen._rows.size(), s.schema.size()])
	if screen._bodies.size() != 8:
		_fail("screen sections %d != 8" % screen._bodies.size())
	screen._push("build_cost.farm", 55)
	if int(s.get_value("build_cost.farm")) != 55:
		_fail("screen push did not reach settings")
	# Wide layout: section rows sit side-by-side in each body.
	var rec: Dictionary = screen._rows["start_gold"]
	if not (rec.row is HBoxContainer):
		_fail("wide row is not horizontal: %s" % str(rec.row.get_class()))
	# Page navigation: selecting a section shows only its body.
	screen.show_section("heroes")
	if screen._section != "heroes":
		_fail("show_section did not select heroes")
	if not screen._bodies["heroes"].visible or screen._bodies["start"].visible:
		_fail("section page bodies not toggled")
	screen.show_share()
	if not screen._share_pane.visible or screen._detail_pane.visible:
		_fail("share page not shown alone")
	screen.show_index()
	if screen._compact and screen._detail_pane.visible:
		_fail("compact index page should hide the detail page")
	# Forced compact rebuild stacks label above controls (VBox rows),
	# replaces sliders/spins with a large value button, and uses ASCII-only
	# labels (no missing-glyph placeholders on iOS).
	screen._force_compact = 1
	screen.rebuild_screen()
	rec = screen._rows["start_gold"]
	if not (rec.row is VBoxContainer):
		_fail("compact row is not stacked: %s" % str(rec.row.get_class()))
	if not rec.has("value_button") or rec.has("slider") or rec.has("spin"):
		_fail("compact numeric row must use a value button only")
	if screen._rows.size() != s.schema.size():
		_fail("compact rebuild lost rows")
	var bool_rec: Dictionary = screen._rows["fog_enabled"]
	if not bool_rec.get("toggle", false):
		_fail("compact bool row is not a toggle button")
	var toggle: Button = bool_rec.check
	var old_fog := bool(s.get_value("fog_enabled"))
	toggle.button_pressed = not old_fog
	if s.get_value("fog_enabled") == old_fog or toggle.text != ("Off" if old_fog else "On"):
		_fail("touch toggle failed to update the value and label")
	# Tapping the value button opens the in-app keypad editor; typing digits
	# and Apply updates the setting without needing an OS keyboard.
	screen._open_editor("start_gold")
	if not screen._editor_layer.visible or screen._editor_key != "start_gold":
		_fail("keypad editor did not open")
	screen._editor_clear()
	for ch in ["1", "2", "3", "4"]:
		screen._editor_press(ch)
	screen._editor_apply()
	if int(s.get_value("start_gold")) != 1234:
		_fail("keypad apply stored %s" % str(s.get_value("start_gold")))
	if screen._editor_layer.visible:
		_fail("keypad editor stayed open after Apply")
	if (rec.value_button as Button).text != "1234":
		_fail("value button not refreshed: %s" % (rec.value_button as Button).text)
	# Invalid entry is rejected with an error and keeps the editor open.
	screen._open_editor("start_gold")
	screen._editor_clear()
	screen._editor_apply()
	if not screen._editor_layer.visible or screen._editor_error.text == "":
		_fail("empty keypad entry was not rejected")
	screen._close_editor()
	# Step buttons move by the schema step and clamp to range.
	s.get_value("start_gold")
	s.set_value("start_gold", 10)
	screen._open_editor("start_gold")
	screen._editor_step(1.0)
	screen._editor_apply()
	if int(s.get_value("start_gold")) != 10 + int(s.entry("start_gold").step):
		_fail("step button did not step: %s" % str(s.get_value("start_gold")))
	# Moving the slider only edits the draft. Rotation/rebuild preserves the
	# draft and only Apply writes it back; Cancel leaves the original intact.
	s.set_value("map_scale", 3)
	screen._open_editor("map_scale")
	if not screen._editor_slider.visible:
		_fail("bounded value editor has no touch slider")
	screen._editor_slider.value = 5
	if int(s.get_value("map_scale")) != 3:
		_fail("slider wrote before Apply")
	screen.rebuild_screen()
	if screen._editor_text != "5" or not screen._editor_layer.visible:
		_fail("settings rebuild lost the open editor's draft")
	screen._close_editor()
	if int(s.get_value("map_scale")) != 3:
		_fail("Cancel wrote the slider draft")
	screen._open_editor("map_scale")
	screen._editor_slider.value = 5
	screen._editor_apply()
	if int(s.get_value("map_scale")) != 5:
		_fail("Apply did not commit the slider draft")
	screen._force_compact = -1
	screen.free()

func _test_shipped_file() -> void:
	if not FileAccess.file_exists("res://settings/game_settings.cfg"):
		_fail("settings/game_settings.cfg missing from the project")
		return
	var s = _settings(USER_TMP, "res://settings/game_settings.cfg")
	if s.shipped_values.is_empty():
		_fail("shipped settings file parsed empty")
	if s.shipped_values.size() < 300:
		_fail("shipped settings file too small: %d keys" % s.shipped_values.size())
	for key in s.shipped_values:
		if not s.entry(key).is_empty():
			continue
		_fail("shipped file holds unknown key: " + key)
