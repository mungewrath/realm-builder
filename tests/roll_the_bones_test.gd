extends SceneTree

const KingdomC = preload("res://scripts/kingdom.gd")
const WorldC = preload("res://scripts/world.gd")
const SettingsC = preload("res://scripts/game_settings.gd")
const SaveC = preload("res://scripts/game_save.gd")
const RollC = preload("res://scripts/roll_the_bones.gd")

var failures := 0

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: " + message)

func _realm(config, roll_seed: int):
	var sim = KingdomC.new()
	var world = WorldC.new()
	if roll_seed >= 0:
		sim.challenge = RollC.begin(roll_seed)
	config.apply_to(sim, world, false)
	world.generate(20261114)
	sim.attach_world(world)
	return sim

func _initialize() -> void:
	var config = SettingsC.new("", "", false)
	config.set_values({"map_scale": 1, "mountain_blobs": 3, "start_gold": 1234, "wild_ecology": false,
		"raids_enabled": false, "fog_enabled": false})
	var goals := {}
	var roster_sizes := {}
	var seen_bans := {}
	var seen_enemies := {}
	var enemy_pool := RollC.enemy_pool(KingdomC.DEN_KINDS)
	for seed_value in range(60):
		var sim = _realm(config, seed_value)
		var goal: Dictionary = sim.challenge.goal
		goals[goal.type] = true
		if goal.type == "gold":
			_check(goal.target >= 450 and goal.target <= 900 and int(goal.target) % 75 == 0,
				"gold goal outside the increased target pool")
		if goal.type == "heroes":
			_check(goal.target in [3, 5, 6], "hero goal outside the increased target pool")
		var roster: Array = sim.challenge.enemies
		roster_sizes[roster.size()] = sim._challenge_density()
		_check(roster.size() >= 2 and roster.size() < enemy_pool.size(),
			"default terrain should yield a mixed subset of enemies")
		for kind in roster:
			seen_enemies[kind] = true
		for kind in sim.challenge.bans:
			seen_bans[kind] = true
		for den in sim.dens.values():
			_check(roster.has(den.kind) or KingdomC.DEN_KINDS[den.kind].get("role") == "prey",
				"unrolled enemy lair seeded")
		for kind in enemy_pool:
			if not roster.has(kind):
				_check(not sim._challenge_den_allowed(kind), "omitted enemy can respawn")
		_check(not sim.building_banned("farm") and not sim.building_banned("house"),
			"farm or house banned")
		if goal.type == "build":
			_check(not sim.building_banned(goal.kind), "construction goal is banned")
		if goal.type == "purge":
			var targets := []
			for pos in sim.dens:
				if sim.dens[pos].kind == goal.kind:
					targets.append(pos)
			_check(targets.size() == goal.target and goal.target > 0, "purge has invalid target count")
			for pos in targets:
				sim._clear_den(pos)
			_check(sim.challenge.won and not sim._challenge_den_allowed(goal.kind),
				"cleared lairs did not win or can respawn")
		sim.agents.clear()
	_check(goals.size() == 5 and roster_sizes.size() > 1, "rolls did not vary across goal and enemy pools")
	var largest_roster: int = roster_sizes.keys().max()
	_check(roster_sizes.get(2, 0.0) > roster_sizes[largest_roster] and roster_sizes[largest_roster] > 1.0,
		"smaller enemy rosters do not get a larger density boost")
	_check(seen_bans.size() == KingdomC.BUILD_COSTS.size() - 2, "not all optional buildings can be banned")
	for kind in ["goblin_den", "bandit_camp", "hag_coven", "kobold_den", "wolf_den", "owlbear_den", "spider_den"]:
		_check(seen_enemies.has(kind), "rolls never included " + kind)

	var run = _realm(config, 25)
	var same = _realm(config, 25)
	_check(run.challenge == same.challenge and run.dens == same.dens, "same seed changed the roll")
	same.agents.clear()
	var standard = _realm(config, -1)
	_check(not standard.wild_ecology and not standard.raids_enabled and standard.challenge.is_empty(),
		"roll mutated base settings")
	standard.agents.clear()
	_check(run.gold == 1234 and run.wild_ecology and run.raids_enabled,
		"run overrides did not preserve unrelated settings")
	var before: int = run.gold
	_check(not run.build_at(run.challenge.bans[0], run.keep_pos) and run.gold == before,
		"banned construction accepted or charged gold")
	_test_progress(run, config)
	run.agents.clear()
	_test_density_override()
	print("RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _test_density_override() -> void:
	var config = SettingsC.new("", "", false)
	config.set_values({"map_scale": 2, "lair_density_exponent": 0.0, "raids_enabled": false})
	for seed_value in range(60):
		var sparse = _realm(config, seed_value)
		var goal: Dictionary = sparse.challenge.goal
		if goal.type != "purge" or goal.kind != "goblin_den":
			sparse.agents.clear()
			continue
		config.set_value("lair_density_exponent", 1.0)
		var dense = _realm(config, seed_value)
		var standard = _realm(config, -1)
		_check(sparse._count_goblin_dens() < dense._count_goblin_dens(),
			"rolled goblin counts did not honor configured lair density")
		_check(dense._count_goblin_dens() > standard._count_goblin_dens() and dense.raids_enabled,
			"rolled goblins did not get a density boost with the scenario override")
		_check(dense.challenge.goal.type == "purge" and dense.challenge.goal.kind == "goblin_den"
			and sparse.challenge.goal.target == sparse._count_goblin_dens()
			and dense.challenge.goal.target == dense._count_goblin_dens(),
			"purge target did not follow the number of lairs seeded")
		var save = SaveC.new("", false)
		var restored: Dictionary = save.restore(save.build_save_data(sparse, sparse.world), config)
		_check(restored.sim.challenge == sparse.challenge
			and restored.sim._count_goblin_dens() == sparse._count_goblin_dens(),
			"loading with new density changed existing lairs or the rolled objective")
		for sim in [sparse, dense, standard, restored.sim]:
			sim.agents.clear()
		return
	_check(false, "no goblin purge rolled for the density test")

func _test_progress(run, config) -> void:
	run.challenge.goal = {"type": "gold", "target": 30}
	_check(run.challenge.progress == 0, "starting purse counted as income")
	run.keep_trickle = 10
	run.tick = run.keep_trickle_ticks
	run._keep_trickle_tick()
	run.deliver({"kind": "collector", "pouch": 15})
	run.gold -= 20
	_check(run.challenge.progress == 25 and not run.challenge.won, "gold is not tracked cumulatively")
	var save = SaveC.new("", false)
	var restored: Dictionary = save.restore(save.build_save_data(run, run.world), config)
	var loaded = restored.sim
	config.apply_to(loaded, loaded.world, true)
	_check(loaded.challenge == run.challenge and loaded.wild_ecology and loaded.raids_enabled,
		"save or live tuning replaced run rules or progress")
	loaded.deliver({"kind": "collector", "pouch": 6})
	_check(loaded.challenge.won and loaded.challenge.progress == 30, "restored gold goal did not complete")
	loaded.challenge.goal = {"type": "food", "target": 8}
	loaded.challenge.won = false
	loaded.challenge.progress = 0
	loaded.deliver({"kind": "peasant", "carrying": 8})
	_check(loaded.challenge.won, "food delivery did not complete objective")
	loaded.challenge.goal = {"type": "heroes", "target": 1}
	loaded.challenge.won = false
	loaded.challenge.progress = 0
	loaded._spawn_hero("warrior")
	_check(loaded.challenge.won, "hero arrival did not complete objective")
	loaded.challenge.goal = {"type": "build", "kind": "house", "target": 2}
	loaded.challenge.won = false
	loaded.challenge.progress = 0
	for p in loaded.buildings:
		if loaded.buildings[p].kind == "house":
			loaded.complete_building(p)
	_check(loaded.challenge.progress == 0, "starting buildings counted toward goal")
	for y in loaded.world.size_y:
		for x in loaded.world.size_x:
			var p := Vector2i(x, y)
			if not loaded.challenge.won and loaded.build_at("house", p):
				_check(not loaded.challenge.won, "unfinished building completed objective")
				loaded.complete_building(p)
	_check(loaded.challenge.won, "finished buildings did not complete objective")
	loaded.agents.clear()
