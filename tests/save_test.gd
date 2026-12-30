extends SceneTree

# Save/load tests: state round-trip, current-settings-on-load, older saves
# missing newly added fields, and the on-disk save slot.

var failed := false

const SETTINGS_TMP := "user://_save_test_settings.cfg"
const SAVE_TMP := "user://_save_test_game.cfg"
const NO_SHIPPED := "res://__save_test_missing__.cfg"
const KingdomC = preload("res://scripts/kingdom.gd")
const WorldC = preload("res://scripts/world.gd")
const SettingsC = preload("res://scripts/game_settings.gd")
const SaveC = preload("res://scripts/game_save.gd")

func _initialize() -> void:
	_cleanup()
	_test_roundtrip()
	_test_current_settings()
	_test_backwards_compatible()
	_test_file_roundtrip()
	print("RESULT: %s" % ["PASS" if not failed else "FAIL"])
	_cleanup()
	quit(1 if failed else 0)

func _fail(msg: String) -> void:
	failed = true
	print("FAIL: " + msg)

func _cleanup() -> void:
	var da = DirAccess.open("user://")
	if da != null:
		da.remove("_save_test_settings.cfg")
		da.remove("_save_test_game.cfg")

func _settings() -> Object:
	return SettingsC.new(SETTINGS_TMP, NO_SHIPPED, false)

func _make_world() -> Object:
	var W = WorldC.new()
	W.configure(1, 48, 32)
	W.generate(4242)
	return W

func _make_sim(W, s) -> Object:
	var sim = KingdomC.new()
	s.apply_to(sim, W, true)
	sim.attach_world(W)
	sim.wild_ecology = false
	sim.heroes_enabled = false
	return sim

func _test_roundtrip() -> void:
	var s = _settings()
	var W = _make_world()
	var sim = _make_sim(W, s)
	# Make a few changes that exercise buildings, dens, bounties, loot, and
	# agents with references to each other.
	var spot := Vector2i(-1, -1)
	sim.gold = 900
	for y in range(3, W.size_y - 3):
		for x in range(3, W.size_x - 3):
			var p := Vector2i(x, y)
			if sim.can_build_at(p, "farm"):
				spot = p
				break
		if spot.x >= 0:
			break
	if spot.x < 0 or not sim.build_at("farm", spot):
		_fail("could not place test farm")
		return
	sim._spawn_hero("warrior")
	var hero = sim.agents[sim.agents.size() - 1]
	hero.xp = 7
	hero.level = 2
	hero.target_agent = sim.agents[0]
	sim.bounties[Vector2i(4, 4)] = {"reward": 18}
	sim.explore_bounties[Vector2i(5, 5)] = {"reward": 12}
	sim.loot_piles[Vector2i(6, 6)] = 33
	for i in 6:
		sim.update()

	var save = SaveC.new(SAVE_TMP, false)
	var data: Dictionary = save.build_save_data(sim, W)
	var restored: Dictionary = save.restore(data, s)
	if restored.is_empty():
		_fail("roundtrip restore returned empty")
		return
	var R = restored.sim
	var RW = restored.world
	for key in ["tick", "gold", "pop", "pop_cap", "farms", "houses",
			"food_delivered", "tax_collected", "tiles_explored",
			"dens_spawned", "wilderness_tended"]:
		if R.get(key) != sim.get(key):
			_fail("roundtrip %s mismatch: %s != %s" % [
				key, str(R.get(key)), str(sim.get(key))])
	if R.buildings != sim.buildings:
		_fail("roundtrip buildings differ")
	if R.dens != sim.dens:
		_fail("roundtrip dens differ")
	if R.explored != sim.explored:
		_fail("roundtrip explored layer differs")
	if R.bounties != sim.bounties or R.explore_bounties != sim.explore_bounties \
			or R.loot_piles != sim.loot_piles:
		_fail("roundtrip flags/loot differ")
	if RW.tiles != W.tiles:
		_fail("roundtrip world tiles differ")
	if RW.size_x != W.size_x or RW.size_y != W.size_y:
		_fail("roundtrip world size differs")
	if R.rng.state != sim.rng.state:
		_fail("roundtrip rng state differs")
	if R.agents.size() != sim.agents.size():
		_fail("roundtrip agent count %d != %d" % [
			R.agents.size(), sim.agents.size()])
		return
	for i in sim.agents.size():
		var a = sim.agents[i]
		var b = R.agents[i]
		for key in ["kind", "pos", "state", "purpose", "target", "inside",
				"hp", "max_hp", "home", "hero_class", "xp", "level",
				"carrying", "pouch", "path"]:
			if a.get(key) != b.get(key):
				_fail("roundtrip agent %d %s differs" % [i, key])
		if a.target_agent != null:
			if b.target_agent == null \
					or R.agents.find(b.target_agent) != sim.agents.find(a.target_agent):
				_fail("roundtrip agent %d target reference lost" % i)
	if sim.collector != null:
		if R.collector == null or R.agents.find(R.collector) \
				!= sim.agents.find(sim.collector):
			_fail("roundtrip collector reference lost")
	# Deterministic continuation: both realms take the same next tick.
	sim.update()
	R.update()
	for key in ["tick", "gold", "pop", "farms", "houses", "food_delivered"]:
		if R.get(key) != sim.get(key):
			_fail("post-load tick diverged on %s: %s != %s" % [
				key, str(R.get(key)), str(sim.get(key))])

func _test_current_settings() -> void:
	var old_s = _settings()
	old_s.set_value("build_cost.farm", 30)
	old_s.set_value("hero_xp_per_level", 11)
	old_s.set_value("keep_trickle", 5)
	var W = _make_world()
	var sim = _make_sim(W, old_s)
	sim.gold = 432
	sim.tick = 40
	var data: Dictionary = SaveC.new(SAVE_TMP, false).build_save_data(sim, W)
	if data.sim.has("hero_xp_per_level") or data.sim.has("keep_trickle") \
			or data.sim.has("build_costs"):
		_fail("save file stored tuning settings")
	var new_s = _settings()
	new_s.set_value("build_cost.farm", 123)
	new_s.set_value("hero_xp_per_level", 77)
	new_s.set_value("keep_trickle", 19)
	new_s.set_value("fog_enabled", false)
	var loaded: Dictionary = SaveC.new(SAVE_TMP, false).restore(data, new_s)
	if loaded.is_empty():
		_fail("current-settings load returned empty")
		return
	var R = loaded.sim
	if int(R.build_cost("farm")) != 123:
		_fail("loaded realm did not use current build cost: %d" % R.build_cost("farm"))
	if int(R.hero_xp_per_level) != 77:
		_fail("loaded realm did not use current hero XP: %d" % R.hero_xp_per_level)
	if int(R.keep_trickle) != 19:
		_fail("loaded realm did not use current trickle: %d" % R.keep_trickle)
	if R.fog_enabled:
		_fail("loaded realm did not use current fog setting")
	if R.gold != 432 or R.tick != 40:
		_fail("current-settings load lost state")
	# A new setting appearing in the schema later is applied automatically.
	var extra = new_s.entry("hero_rest_ticks")
	if not extra.is_empty():
		new_s.set_value("hero_rest_ticks", 99)
		var loaded2: Dictionary = SaveC.new(SAVE_TMP, false).restore(data, new_s)
		if int(loaded2.sim.hero_rest_ticks) != 99:
			_fail("new live setting not applied on load")

func _test_backwards_compatible() -> void:
	var s = _settings()
	var W = _make_world()
	var sim = _make_sim(W, s)
	sim.gold = 777
	sim.tick = 123
	var save = SaveC.new(SAVE_TMP, false)
	var data: Dictionary = save.build_save_data(sim, W)
	# Simulate an older save written before these fields/settings existed.
	for key in ["hero_history", "corpses_buried", "plague_outbreaks",
			"dens_migrated", "fog_version", "rng_state", "explored"]:
		data.sim.erase(key)
	data.world.erase("rng_state")
	for row in data.agents:
		row.erase("leisure_left")
		row.erase("flee_nerve")
	data.erase("version")
	var loaded: Dictionary = save.restore(data, s)
	if loaded.is_empty():
		_fail("older save missing fields failed to load")
		return
	var R = loaded.sim
	if R.gold != 777 or R.tick != 123:
		_fail("older save lost core state")
	if R.explored.size() != W.size_x * W.size_y:
		_fail("older save did not rebuild explored layer")
	if not R.hero_history.is_empty():
		_fail("older save did not default missing history")
	if R.agents.is_empty():
		_fail("older save lost agents")
	# Unreadable/future versions fail cleanly instead of half-loading.
	var future: Dictionary = save.build_save_data(sim, W)
	future["version"] = 999
	if not save.restore(future, s).is_empty():
		_fail("future save version accepted")

func _test_file_roundtrip() -> void:
	var s = _settings()
	var W = _make_world()
	var sim = _make_sim(W, s)
	sim.gold = 555
	sim.tick = 17
	var save = SaveC.new(SAVE_TMP, false)
	if save.has_save():
		_fail("temp save path already exists")
	if save.save_game(sim, W) != OK:
		_fail("save_game failed")
		return
	if not save.has_save():
		_fail("has_save false after writing")
	var loaded: Dictionary = save.load_game(s)
	if loaded.is_empty():
		_fail("load_game returned empty")
		return
	if loaded.sim.gold != 555 or loaded.sim.tick != 17:
		_fail("file roundtrip lost state")
	if loaded.world.tiles != W.tiles:
		_fail("file roundtrip lost world tiles")
