extends SceneTree

# M3 raid tests: den placement, the den mood machine (weighted lurk/prowl/
# forage/raid with durations and post-raid rest), goblin behavior states,
# razes (soft-fail recovery), den growth on successful raids, guard
# spawning/interception, den clearing, and a long-run sim without deadlock
# or extinction.

var failed := false

func _initialize() -> void:
	_test_dens_spawned()
	_test_dens_can_squat_anywhere()
	_test_den_muster_jitter()
	_test_raid_pacing()
	_test_goblin_behaviors()
	_test_raid_targets_prefer_farms()
	_test_raids_do_not_scatter_peasants()
	_test_raiders_damage_before_razing()
	_test_raid_razes_and_recovery()
	_test_den_growth()
	_test_guards_spawn_and_intercept()
	_test_combat_interrupts_behavior()
	_test_monsters_target_peasants()
	_test_raiders_focus_buildings()
	_test_single_target_combat()
	_test_guard_leash_and_no_siege()
	_test_guards_defend_frontier_halls()
	_test_guard_behavior_pacing()
	_test_guard_respawn()
	_test_den_respawn()
	_test_long_run()
	print("RESULT: %s" % ["PASS" if not failed else "FAIL"])
	quit(1 if failed else 0)

func _fail(msg: String) -> void:
	failed = true
	print("FAIL: " + msg)

func _make_sim(seed_value: int):
	var WorldC = load("res://scripts/world.gd").new()
	WorldC.generate(seed_value)
	var sim = load("res://scripts/kingdom.gd").new()
	sim.seed_starting_buildings = false
	sim.wild_ecology = false # warband accounting; ecology has its own suite
	sim.attach_world(WorldC)
	sim.building_padding = false
	sim.building_footprints = false # existing fixtures stay 1x1; footprint checks live in sim_test
	sim.unit_collision = false
	sim.set_fog_enabled(false) # warband accounting without fog gates
	sim.keep_trickle = 0 # exact gold accounting; trickle has its own check
	# Heroes (M4) have their own suite: warrior attraction would muddy the
	# raid/guard accounting here.
	sim.heroes_enabled = false
	return sim

# Bias the den to raid as soon as its mood expires; speed up musters. The
# long rest must span the whole march so "one raid at a time" holds.
func _raid_only(sim) -> void:
	sim.den_intent_weights = {"lurk": 0, "prowl": 0, "forage": 0, "raid": 100}
	sim.den_raid_rest = 200
	sim.den_muster_ticks = 5

func _only_den(sim) -> void:
	var keep: Vector2i = sim.dens.keys()[0]
	for p in sim.dens.keys():
		if p != keep:
			sim.dens.erase(p)

func _count(sim, kind: String) -> int:
	var n := 0
	for a in sim.agents:
		if a.kind == kind:
			n += 1
	return n

func _count_raiders(sim) -> int:
	var n := 0
	for a in sim.agents:
		if a.kind == "goblin" and a.purpose == "raid":
			n += 1
	return n

func _build_farm(sim, spot: Vector2i = Vector2i(-99, -99)) -> Vector2i:
	var farm: Vector2i = spot if spot.x > -90 else sim.keep_pos + Vector2i(1, 1)
	sim.build_at("farm", farm)
	for i in 60:
		sim.update()
		if sim.buildings[farm].complete:
			break
	if not sim.buildings[farm].complete:
		_fail("farm never completed at %s" % farm)
	return farm

func _test_dens_can_squat_anywhere() -> void:
	# Dens are hill-lovers, not hill-prisoners: with the hill preference
	# forced off, a lair must still find a reachable patch of wild ground.
	var sim = _make_sim(111)
	sim.den_mountain_preference = 0.0
	for p in sim.dens.keys():
		sim.dens.erase(p)
	for _i in 8:
		var site: Vector2i = sim._pick_goblin_den_site()
		if site.x < 0:
			_fail("no wild den site found")
			return
		var t: int = sim.world.get_terrain(site)
		if t == sim.world.MOUNTAIN or t == sim.world.WATER:
			_fail("wild-preference den squatted on terrain %d" % t)
			return
		if Vector2(site).distance_to(Vector2(sim.keep_pos)) < sim.DEN_WILD_MIN:
			_fail("wild den site too close to the keep")
			return
		for b in sim.buildings:
			if Vector2(b).distance_to(Vector2(site)) < sim.DEN_CIV_CLEARANCE:
				_fail("wild den site too close to a building")
				return
		if sim.find_path(site, sim.keep_pos).is_empty():
			_fail("wild den site is not reachable")
			return
		sim._place_goblin_den(site)

func _test_dens_spawned() -> void:
	var sim = _make_sim(101)
	if sim.dens.is_empty():
		_fail("no dens spawned in the wilds")
		return
	var foods := {}
	for p in sim.dens:
		# Dens prefer mountains but may take any wild ground: never water,
		# never another blocking terrain.
		var t: int = sim.world.get_terrain(p)
		if t != sim.world.MOUNTAIN and t != sim.world.GRASS \
				and t != sim.world.FOREST and t != sim.world.SWAMP:
			_fail("den on unwalkable terrain at %s" % p)
		if int(sim.dens[p].level) < 1 or int(sim.dens[p].hp) <= 0:
			_fail("den at %s has bad level/hp" % p)
		var food := int(sim.dens[p].food)
		foods[food] = true
		if food < sim.DEN_START_FOOD_MIN or food > sim.DEN_START_FOOD_MAX:
			_fail("den at %s started with out-of-range food %d" % [p, food])
		if sim.dens[p].intent == "":
			_fail("den at %s has no initial mood" % p)
		# The den must have a way down into the realm.
		var door: Vector2i = sim.den_doorstep(p, sim.keep_pos)
		if door == p:
			_fail("den at %s has no walkable doorstep" % p)
	# Starting larders vary, so the dens do not all turn hungry together.
	if foods.size() < 2:
		_fail("goblin dens all started with the same food: %s" % foods.keys())
	if _count(sim, "goblin") != 0:
		_fail("goblins should muster over time, not at world creation")

func _test_den_muster_jitter() -> void:
	# Dens start on a jittered muster clock, and every later muster rolls a
	# fresh wait between 1x and 2x the base interval.
	var sim = _make_sim(181)
	var lo: int = sim.den_muster_ticks
	var hi: int = lo * 2
	var seen := {}
	for p in sim.dens:
		var wait := int(sim.dens[p].next_muster)
		if wait < lo or wait > hi:
			_fail("initial den muster wait out of range: %d" % wait)
		seen[wait] = true
	if seen.size() < 2:
		_fail("initial den musters were not jittered")
	var p: Vector2i = sim.dens.keys()[0]
	var den: Dictionary = sim.dens[p]
	seen.clear()
	for i in 20:
		den.next_muster = 1
		sim._den_muster(p, den, 999)
		var wait := int(den.next_muster)
		if wait < lo or wait > hi:
			_fail("den muster interval out of range: %d" % wait)
		seen[wait] = true
	if seen.size() < 2:
		_fail("den muster intervals were not jittered")

func _test_raid_pacing() -> void:
	var sim = _make_sim(103)
	_raid_only(sim)
	_build_farm(sim)
	var saw_raid := false
	for i in 300:
		sim.update()
		if _count_raiders(sim) > 0:
			saw_raid = true
			# While a den's own raiders are out, it must be resting — no
			# second warband from the same den.
			for p in sim.dens:
				var out := 0
				for a in sim.agents:
					if a.kind == "goblin" and a.home == p and a.purpose == "raid":
						out += 1
				if out > 0 and sim.dens[p].intent != "rest":
					_fail("den %s raided without entering its rest mood" % p)
					return
	if not saw_raid:
		_fail("no raid launched under raid-only mood bias")
		return
	# Give the warband time to come home before judging.
	for i in 300:
		sim.update()
		if _count_raiders(sim) == 0:
			break
	var raiders_left := _count_raiders(sim)
	if raiders_left != 0:
		_fail("raiders never came home: %d still out" % raiders_left)

func _test_goblin_behaviors() -> void:
	# Default weights: over a long window the den must show every mood, and
	# individual goblins must be seen in personal states.
	var sim = _make_sim(107)
	_build_farm(sim)
	var moods := {}
	var behaviors := {}
	var max_food := 0
	for i in 900:
		sim.update()
		for p in sim.dens:
			max_food = maxi(max_food, int(sim.dens[p].food))
			if sim.dens[p].intent == "rest":
				moods["rest"] = true
		for k in sim.intents_seen:
			moods[k] = true
		for a in sim.agents:
			if a.kind == "goblin":
				behaviors[a.behavior] = true
	# The raid mood shows up in intents_seen the moment it is rolled; the
	# den's live intent flips straight to "rest" while the warband is out.
	for m in ["lurk", "prowl", "forage", "raid", "rest"]:
		if not moods.has(m):
			_fail("den mood %s never occurred in 900 ticks (seen %s)" % [m, moods.keys()])
	for b in ["lurk", "wander", "prowl", "forage"]:
		if not behaviors.has(b):
			_fail("goblin behavior %s never occurred (seen %s)" % [b, behaviors.keys()])
	# Hungry dens must actually attack, not just skulk: with default weights
	# a live raid must happen within the window.
	if sim.raids_launched == 0:
		_fail("no raid ever launched under default hunger weights")
	# Foraging must actually stock the den's larder at least once.
	if max_food <= 8:
		_fail("foragers never added to the den's provisions (max food %d)" % max_food)

func _test_raid_targets_prefer_farms() -> void:
	# A farm in sight wins even when a house is closer. With no farm in sight
	# the warband falls on the nearest building instead.
	var sim = _make_sim(171)
	sim.buildings.clear()
	var farm := Vector2i(0, 0)
	var house := Vector2i(2, 0)
	sim.buildings[farm] = {"kind": "farm", "complete": true, "tax": 0}
	sim.buildings[house] = {"kind": "house", "complete": true, "tax": 0}
	if sim._nearest_raid_target(Vector2i(10, 0)) != farm:
		_fail("raiders ignored an in-sight farm for a closer house")
	var beyond := Vector2i(sim.RAID_FARM_SIGHT + 30, 0)
	if sim._nearest_raid_target(beyond) != house:
		_fail("raiders ignored the nearest building when no farm was in sight")
	# Other standing buildings are valid fallbacks too.
	var training := Vector2i(4, 0)
	sim.buildings[training] = {"kind": "training_hall", "complete": true}
	sim.buildings.erase(house)
	if sim._nearest_raid_target(beyond) != training:
		_fail("raiders would not fall on a nearby non-farm building")

func _test_raids_do_not_scatter_peasants() -> void:
	# A raid is a threat on the horizon, not a panic button: peasants keep
	# working until an enemy is actually upon them.
	var sim = _make_sim(175)
	var farm: Vector2i = sim.keep_pos + Vector2i(1, 1)
	sim.buildings[farm] = {"kind": "farm", "complete": true, "tax": 0, "progress": 4}
	var AgentC = load("res://scripts/agents.gd")
	var p = AgentC.new()
	p.setup(sim, "peasant", farm)
	p.target = farm
	p.purpose = AgentC.FARM
	p.state = AgentC.ACTING
	sim.agents.append(p)
	sim._launch_raid(sim.dens.keys()[0], [])
	if p.state == AgentC.FLEEING:
		_fail("peasant fled when a raid was launched")
	if sim.last_event.findn("flee") != -1:
		_fail("raid launch still announced fleeing peasants")

func _test_raiders_damage_before_razing() -> void:
	# A raider hammers at a building's health instead of vanishing it on a
	# timer. The final blow still razes the structure.
	var sim = _make_sim(177)
	sim.buildings.clear()
	var farm := Vector2i(0, 0)
	var max_hp: int = sim.building_max_hp("farm")
	sim.buildings[farm] = {"kind": "farm", "complete": true, "tax": 0,
		"hp": max_hp, "max_hp": max_hp}
	var AgentC = load("res://scripts/agents.gd")
	var g = AgentC.new()
	g.setup(sim, "goblin", farm)
	g.home = sim.dens.keys()[0]
	g.hp = 99
	g.max_hp = 99
	g.state = AgentC.ACTING
	g.purpose = AgentC.RAID
	g.target = farm
	g.work_left = 1
	g.path = []
	sim.agents.append(g)
	var before: int = int(sim.buildings[farm].hp)
	sim.update()
	if not sim.buildings.has(farm):
		_fail("goblin razed a building without first damaging it")
		return
	if int(sim.buildings[farm].hp) >= before:
		_fail("goblin did not damage building before razing")
	var saw_hit := false
	for e in sim.combat_feedback:
		if e.tile == farm and e.side == "foe" and int(e.amount) > 0:
			saw_hit = true
	if not saw_hit:
		_fail("building damage produced no combat feedback")
	for i in 40:
		if not sim.buildings.has(farm):
			break
		sim.update()
	if sim.buildings.has(farm):
		_fail("goblin never finished off the building")

func _test_raid_razes_and_recovery() -> void:
	var sim = _make_sim(109)
	_raid_only(sim)
	sim.goblin_hp = 99
	var farm: Vector2i = _build_farm(sim)
	if sim.farms != 1:
		_fail("farm not ready for raze test")
		return
	for i in 400:
		sim.update()
		if not sim.buildings.has(farm):
			break
	if sim.buildings.has(farm):
		_fail("farm never razed by warband")
	else:
		if sim.farms != 0:
			_fail("farm count not decremented on raze")
		if not sim.can_build_at(farm):
			_fail("razed tile not rebuildable")
		if sim.buildings_razed < 1:
			_fail("raze not accounted")
		# Wait for the warband to finish its business and go home.
		sim.shortage_grace = 10000
		for i in 300:
			sim.update()
			if _count_raiders(sim) == 0:
				break
		# Recovery: rebuild the farm; economy resumes.
		sim.gold = 100
		if not sim.build_at("farm", farm):
			_fail("rebuild on razed tile refused")
		for i in 80:
			sim.update()
			if sim.buildings.has(farm) and sim.buildings[farm].complete:
				break
		if not (sim.buildings.has(farm) and sim.buildings[farm].complete):
			_fail("farm never rebuilt after raze")

func _test_den_growth() -> void:
	var sim = _make_sim(131)
	_raid_only(sim)
	sim.goblin_hp = 99
	_build_farm(sim)
	var levels := {}
	for p in sim.dens:
		levels[p] = int(sim.dens[p].level)
	var grew := false
	for i in 500:
		sim.update()
		for p in sim.dens:
			if int(sim.dens[p].level) > levels.get(p, 0):
				grew = true
				break
		if grew:
			break
	if not grew:
		_fail("successful raid did not grow any den")

func _test_guards_spawn_and_intercept() -> void:
	var sim = _make_sim(137)
	# Strong guards (set before the guardhouse spawns them) must repel raids.
	sim.guard_hp = 99
	sim.goblin_hp = 2
	_raid_only(sim)
	var gh1: Vector2i = sim.keep_pos + Vector2i(1, 1)
	var gh2: Vector2i = sim.keep_pos + Vector2i(-1, -1)
	sim.gold = 2 * sim.BUILD_COSTS["guardhouse"] + sim.BUILD_COSTS["farm"]
	sim.build_at("guardhouse", gh1)
	sim.build_at("guardhouse", gh2)
	for i in 60:
		sim.update()
		if sim.buildings.has(gh1) and sim.buildings[gh1].complete \
				and sim.buildings.has(gh2) and sim.buildings[gh2].complete:
			break
	if not (sim.buildings.has(gh1) and sim.buildings[gh1].complete \
			and sim.buildings.has(gh2) and sim.buildings[gh2].complete):
		_fail("guardhouse never completed")
		return
	if _count(sim, "guard") != 2 * sim.GUARDS_PER_GUARDHOUSE:
		_fail("guardhouse did not spawn guards")
	# Keep a single den: two dens raiding in sync are meant to overwhelm
	# even a strong watch; that pressure belongs to the long-run test.
	_only_den(sim)
	_build_farm(sim, sim.keep_pos + Vector2i(2, 2))
	var saw_intercept := false
	for i in 600:
		sim.update()
		for a in sim.agents:
			if a.kind == "guard" and a.purpose == "intercept":
				saw_intercept = true
				break
	if not saw_intercept:
		_fail("guards never moved to intercept")
	# With strong guards, no building should survive razed.
	if sim.buildings_razed > 0:
		_fail("guards failed to protect buildings: razed=%d" % sim.buildings_razed)

func _test_combat_interrupts_behavior() -> void:
	var sim = _make_sim(139)
	var gh: Vector2i = sim.keep_pos + Vector2i(1, 1)
	sim.build_at("guardhouse", gh)
	for i in 60:
		sim.update()
		if sim.buildings.has(gh) and sim.buildings[gh].complete:
			break
	# Put a goblin mid-walk next to a guard: it must stop and fight, then
	# resume once the threat is gone.
	var a = load("res://scripts/agents.gd").new()
	a.setup(sim, "goblin", gh)
	a.home = sim.dens.keys()[0]
	sim.agents.append(a)
	# Keep the test goblin out of the flee/behavior machinery: pinned in
	# place, unkillable, so only the interrupt logic is under test.
	a.hp = 99
	a.max_hp = 99
	a.assign(gh, "wander")
	a.behavior_left = 999
	for i in 60:
		sim.update()
		if a.tile() == gh:
			break
	if a.tile() != gh:
		_fail("goblin never wandered to the guard")
	var guard_ref = null
	for g in sim.agents:
		if g.kind == "guard":
			guard_ref = g
	if guard_ref == null:
		_fail("no guard present for interrupt test")
		return
	# Park a single guard next to the goblin and freeze both.
	for g in sim.agents:
		if g.kind == "guard" and g != guard_ref:
			g.hp = 0
	sim.update() # reap the extras
	guard_ref.state = "idle"
	guard_ref.purpose = ""
	guard_ref.pos = Vector2(gh) + Vector2(0.5, 0.5)
	guard_ref.path = []
	guard_ref.hp = 99
	guard_ref.max_hp = 99
	a.state = "idle"
	a.purpose = ""
	a.path = []
	a.pos = Vector2(gh) + Vector2(1.5, 0.5) # adjacent, not same tile
	a.fighting = false
	a.behavior_left = 999
	sim.update()
	if not a.fighting:
		_fail("goblin did not switch to fighting under attack")
	var hp_before: int = a.hp
	for i in 20:
		sim.update()
		if a.hp < hp_before:
			break
	if a.hp >= hp_before:
		_fail("fighting goblin took no damage")
	# Remove the guard and any villagers near the pair: this test isolates
	# whether the goblin disengages once its defender is gone.
	for g in sim.agents:
		if g.kind == "guard" \
				or (g.kind == "peasant" and g.adjacent_to(a.tile())):
			g.hp = 0
	sim.update()
	sim.update()
	if a.fighting:
		_fail("goblin kept fighting with no guard nearby")

func _test_monsters_target_peasants() -> void:
	# Monsters are not content to chew on walls: a peasant in reach is prey.
	var sim = _make_sim(179)
	sim.raids_enabled = false
	sim.agents.clear()
	sim.pop = 3
	sim.shortage_grace = 100000
	var AgentC = load("res://scripts/agents.gd")
	var peasant = AgentC.new()
	peasant.setup(sim, "peasant", sim.keep_pos)
	peasant.home = sim.keep_pos
	peasant.hp = 1 # a single blow drops this one before it can flee
	peasant.max_hp = 1
	sim.agents.append(peasant)
	var g = AgentC.new()
	g.setup(sim, "goblin", sim.keep_pos + Vector2i(1, 0))
	g.home = sim.dens.keys()[0]
	g.hp = 99
	g.max_hp = 99
	g.state = AgentC.IDLE
	g.purpose = ""
	sim.agents.append(g)
	for i in 200:
		sim.update()
		if not sim.agents.has(peasant):
			break
	if sim.agents.has(peasant):
		_fail("goblin never attacked an adjacent peasant")
		return
	if sim.peasants_lost < 1:
		_fail("slain peasant was not counted")
	if sim.pop != 2:
		_fail("slain peasant did not reduce the population: %d" % sim.pop)

func _test_raiders_focus_buildings() -> void:
	# A warband on a building raid is not distracted by workers underfoot:
	# it keeps hammering the structure while the peasant survives beside it.
	var sim = _make_sim(183)
	sim.raids_enabled = false
	sim.agents.clear()
	sim.pop = 1
	var AgentC = load("res://scripts/agents.gd")
	var farm := Vector2i(0, 0)
	var max_hp: int = sim.building_max_hp("farm")
	sim.buildings.clear()
	sim.buildings[farm] = {"kind": "farm", "complete": true, "tax": 0,
		"hp": max_hp, "max_hp": max_hp}
	var peasant = AgentC.new()
	peasant.setup(sim, "peasant", farm + Vector2i(1, 0))
	peasant.home = sim.keep_pos
	sim.agents.append(peasant)
	var g = AgentC.new()
	g.setup(sim, "goblin", farm)
	g.home = sim.dens.keys()[0]
	g.hp = 99
	g.max_hp = 99
	g.state = AgentC.ACTING
	g.purpose = AgentC.RAID
	g.target = farm
	g.work_left = 1
	g.path = []
	sim.agents.append(g)
	var before_hp: int = int(sim.buildings[farm].hp)
	var peasant_hp: int = int(peasant.hp)
	sim.update()
	if sim.buildings.has(farm) and int(sim.buildings[farm].hp) >= before_hp:
		_fail("committed raider ignored the building under its feet")
	if int(peasant.hp) < peasant_hp:
		_fail("committed raider turned on a passing peasant")

func _test_single_target_combat() -> void:
	# One attacker strikes one foe per tick. Adjacent guards must not both
	# lose health to the same goblin in a single round.
	var sim = _make_sim(181)
	sim.raids_enabled = false
	sim.agents.clear()
	var AgentC = load("res://scripts/agents.gd")
	var tile: Vector2i = sim.keep_pos + Vector2i(4, 4)
	var g = AgentC.new()
	g.setup(sim, "goblin", tile)
	g.home = sim.dens.keys()[0]
	g.hp = 999
	g.max_hp = 999
	g.state = AgentC.IDLE
	g.purpose = ""
	g.pos = Vector2(tile) + Vector2(0.5, 0.5)
	g.path = []
	sim.agents.append(g)
	var guards := []
	for off in [Vector2i(1, 0), Vector2i(-1, 0)]:
		var gd = AgentC.new()
		gd.setup(sim, "guard", tile + off)
		gd.home = sim.keep_pos
		gd.hp = 999
		gd.max_hp = 999
		gd.state = AgentC.IDLE
		gd.purpose = ""
		gd.pos = Vector2(tile + off) + Vector2(0.5, 0.5)
		gd.path = []
		sim.agents.append(gd)
		guards.append(gd)
	var landed := false
	for i in 200:
		var before := [int(guards[0].hp), int(guards[1].hp)]
		sim.update()
		var struck := 0
		for j in 2:
			if int(guards[j].hp) < int(before[j]):
				struck += 1
				landed = true
		if struck > 1:
			_fail("one monster struck %d guards in a single tick" % struck)
			return
	if not landed:
		_fail("monster never landed a hit in the single-target check")

func _test_guard_leash_and_no_siege() -> void:
	# Guards defend the settlement: they chase raiders inside the leash,
	# never storm dens (that is hero work) and never stray into the wilds.
	var sim = _make_sim(149)
	sim.guard_hp = 99
	sim.goblin_hp = 2
	_raid_only(sim)
	var gh: Vector2i = sim.keep_pos + Vector2i(1, 1)
	sim.build_at("guardhouse", gh)
	for i in 60:
		sim.update()
		if sim.buildings.has(gh) and sim.buildings[gh].complete:
			break
	var den_pos: Vector2i = sim.dens.keys()[0]
	_only_den(sim)
	_build_farm(sim, sim.keep_pos + Vector2i(2, 2))
	for i in 1200:
		sim.update()
		for a in sim.agents:
			if a.kind == "guard" \
					and Vector2(a.tile()).distance_to(Vector2(sim.keep_pos)) \
						> sim.GUARD_LEASH + 4.0:
				_fail("guard strayed beyond the leash at %s" % a.tile())
				return
	if sim.dens_cleared > 0:
		_fail("guards stormed the den; that is hero work")
	if not sim.dens.has(den_pos):
		_fail("den vanished without being cleared properly")
	if sim.buildings_razed > 0:
		_fail("guards failed to protect buildings: razed=%d" % sim.buildings_razed)

func _test_guards_defend_frontier_halls() -> void:
	# Regression: treeline halls (grove / ranger hut) stand beyond the
	# Palace leash, and a guardhouse raised beside one patrols there —
	# its watch must answer a raid on the hall instead of ignoring a
	# raider a few tiles away. A raider on the wild-side doorstep of a
	# hall inside the leash likewise counts through the hall he is
	# hammering, not just the tile he stands on.
	var AgentC = load("res://scripts/agents.gd")
	for kind in ["herbalist_grove", "ranger_hut"]:
		var sim = _make_sim(191)
		sim.guard_hp = 99
		for p in sim.dens:
			sim.dens[p].next_muster = 100000
		var gh: Vector2i = sim.keep_pos + Vector2i(14, 4)
		var hall: Vector2i = sim.keep_pos + Vector2i(14, 0)
		if sim.dens.has(gh) or sim.dens.has(hall):
			_fail("frontier hall placement collided with a den")
			return
		sim.buildings[hall] = {"kind": kind, "complete": true, "tax": 0,
			"hp": 999, "max_hp": 999}
		sim.buildings[gh] = {"kind": "guardhouse", "complete": true,
			"tax": 0, "hp": 999, "max_hp": 999}
		for i in sim.GUARDS_PER_GUARDHOUSE:
			sim._spawn_guard(gh)
		var door: Vector2i = hall + Vector2i(3, 0)
		if Vector2(door).distance_to(Vector2(sim.keep_pos)) <= sim.GUARD_LEASH:
			_fail("frontier doorstep inside the Palace leash; test is void")
			return
		var g = AgentC.new()
		g.setup(sim, "goblin", door)
		g.pos = Vector2(door) + Vector2(0.5, 0.5)
		g.home = sim.dens.keys()[0]
		g.hp = 99
		g.max_hp = 99
		g.state = AgentC.ACTING
		g.purpose = AgentC.RAID
		g.target = hall
		g.work_left = 1
		g.path = []
		sim.agents.append(g)
		var saw := false
		for i in 30:
			sim.update()
			for a in sim.agents:
				if a.kind == "guard" and a.purpose == "intercept" \
						and a.target_agent == g:
					saw = true
					break
			if saw:
				break
		if not saw:
			_fail("guards ignored a raid on a frontier %s beside their guardhouse" % kind)
			return
	# Far-side doorstep: hall inside the Palace leash, raider beyond it.
	var sim2 = _make_sim(193)
	sim2.guard_hp = 99
	for p in sim2.dens:
		sim2.dens[p].next_muster = 100000
	var gh2: Vector2i = sim2.keep_pos + Vector2i(3, 3)
	var hall2: Vector2i = sim2.keep_pos + Vector2i(9, 0)
	sim2.buildings[hall2] = {"kind": "herbalist_grove", "complete": true,
		"tax": 0, "hp": 999, "max_hp": 999}
	sim2.buildings[gh2] = {"kind": "guardhouse", "complete": true,
		"tax": 0, "hp": 999, "max_hp": 999}
	for i in sim2.GUARDS_PER_GUARDHOUSE:
		sim2._spawn_guard(gh2)
	var door2: Vector2i = sim2.keep_pos + Vector2i(13, 0)
	var g2 = AgentC.new()
	g2.setup(sim2, "goblin", door2)
	g2.pos = Vector2(door2) + Vector2(0.5, 0.5)
	g2.home = sim2.dens.keys()[0]
	g2.hp = 99
	g2.max_hp = 99
	g2.state = AgentC.ACTING
	g2.purpose = AgentC.RAID
	g2.target = hall2
	g2.work_left = 1
	g2.path = []
	sim2.agents.append(g2)
	var saw2 := false
	for i in 30:
		sim2.update()
		for a in sim2.agents:
			if a.kind == "guard" and a.purpose == "intercept" \
					and a.target_agent == g2:
				saw2 = true
				break
		if saw2:
			break
	if not saw2:
		_fail("guards ignored a raider hammering a hall inside the leash from its far doorstep")

func _test_guard_behavior_pacing() -> void:
	# Guards take short turns — a patrol round or a spell of lurking — and a
	# fallen guard is replaced promptly rather than after a long absence.
	var sim = _make_sim(161)
	if sim.guard_retrain_ticks > 60:
		_fail("fallen guards take %d ticks to retrain" % sim.guard_retrain_ticks)
	var gh: Vector2i = sim.keep_pos + Vector2i(1, 1)
	sim.build_at("guardhouse", gh)
	for i in 60:
		sim.update()
		if sim.buildings.has(gh) and sim.buildings[gh].complete:
			break
	var g = null
	for a in sim.agents:
		if a.kind == "guard":
			g = a
			break
	if g == null:
		_fail("no guard to test behavior pacing")
		return
	for i in 50:
		sim._roll_guard_behavior(g)
		if g.behavior_left < sim.guard_idle_min \
				or g.behavior_left > sim.guard_idle_max:
			_fail("guard behavior window out of range: %d" \
				% g.behavior_left)
			return
	if sim.guard_idle_min > 5 or sim.guard_idle_max < 10:
		_fail("guard windows drifted: %d..%d" \
			% [sim.guard_idle_min, sim.guard_idle_max])

func _test_guard_respawn() -> void:
	var sim = _make_sim(163)
	var gh: Vector2i = sim.keep_pos + Vector2i(1, 1)
	sim.build_at("guardhouse", gh)
	for i in 60:
		sim.update()
		if sim.buildings.has(gh) and sim.buildings[gh].complete:
			break
	if _count(sim, "guard") != sim.GUARDS_PER_GUARDHOUSE:
		_fail("guardhouse did not staff up")
		return
	sim.guard_retrain_ticks = 20
	var dead = null
	for a in sim.agents:
		if a.kind == "guard":
			dead = a
			break
	dead.hp = 0
	sim.update() # reap
	if _count(sim, "guard") != sim.GUARDS_PER_GUARDHOUSE - 1:
		_fail("guard did not die in respawn test")
		return
	var back := false
	for i in 200:
		sim.update()
		if _count(sim, "guard") == sim.GUARDS_PER_GUARDHOUSE:
			back = true
			break
	if not back:
		_fail("guardhouse never re-trained a fallen guard")

func _test_den_respawn() -> void:
	# A cleared den buys peace, but the wild regrows lairs from time to
	# time — never above the cap, never on civilization's doorstep.
	var sim = _make_sim(167)
	sim.den_respawn_rest = 50
	var before: int = sim.dens.size()
	var pre := {}
	for p in sim.dens:
		pre[p] = true
	var doomed: Vector2i = sim.dens.keys()[0]
	sim._clear_den(doomed)
	if sim.dens.size() != before - 1:
		_fail("den not cleared in respawn test")
		return
	var respawned := false
	var new_pos := Vector2i(-1, -1)
	for i in 3000:
		sim.update()
		if sim.dens_spawned > 0:
			for p in sim.dens:
				if not pre.has(p):
					new_pos = p
					respawned = true
			if respawned:
				break
	if not respawned:
		_fail("cleared den never regrew in 3000 ticks")
		return
	var den: Dictionary = sim.dens[new_pos]
	if int(den.level) != 1 or int(den.hp) <= 0:
		_fail("respawned den not fresh at %s" % new_pos)
	var door: Vector2i = sim.den_doorstep(new_pos, sim.keep_pos)
	if Vector2(door).distance_to(Vector2(sim.keep_pos)) < sim.DEN_WILD_MIN:
		_fail("respawned den too close to the keep at %s" % new_pos)
	for p in sim.buildings:
		if Vector2(p).distance_to(Vector2(door)) < sim.DEN_CIV_CLEARANCE \
				and p != sim.keep_pos:
			_fail("respawned den too close to building at %s" % p)
			break

func _test_long_run() -> void:
	# ~10 game years with default pacing: raids must fire, the den must show
	# a varied life, realm must survive, nothing may wedge. Dens are made
	# effectively un-clearable so the wild half of the ecology persists.
	var sim = _make_sim(151)
	for p in sim.dens:
		sim.dens[p].hp = 999
	var spots := [
		sim.keep_pos + Vector2i(1, 1),
		sim.keep_pos + Vector2i(-1, 1),
		sim.keep_pos + Vector2i(1, -1),
		sim.keep_pos + Vector2i(-1, -1),
	]
	sim.gold = 2 * sim.BUILD_COSTS["farm"] + sim.BUILD_COSTS["house"] \
		+ sim.BUILD_COSTS["guardhouse"]
	sim.build_at("farm", spots[0])
	sim.build_at("farm", spots[1])
	sim.build_at("house", spots[2])
	sim.build_at("guardhouse", spots[3])
	for i in 100:
		sim.update()
	var raids_mid: int = sim.raids_launched
	for i in 2600:
		sim.update()
	if sim.raids_launched == raids_mid:
		_fail("no raids in long run")
	if not sim.intents_seen.has("raid"):
		_fail("den never picked the raid mood")
	var moods := 0
	for k in sim.intents_seen:
		moods += 1
	if moods < 3:
		_fail("den mood machine too one-dimensional: %s" % sim.intents_seen.keys())
	if sim.pop < 1:
		_fail("total extinction in long run")
	if sim.gold < 0:
		_fail("negative gold in long run")
	if sim.farms < 0 or sim.houses < 0:
		_fail("negative building counts")
	for p in sim.dens:
		if int(sim.dens[p].food) < 0 or int(sim.dens[p].gold) < 0:
			_fail("negative den stores")
	var valid_states := ["idle", "to_target", "acting", "returning", "fleeing"]
	for a in sim.agents:
		if not sim.world.in_bounds(a.tile()):
			_fail("agent out of bounds at %s" % a.tile())
		if not valid_states.has(a.state):
			_fail("bad agent state: %s" % a.state)
		if a.state == "acting" and a.work_left < 0:
			_fail("agent stuck acting")
	for p in sim.buildings:
		if not sim.buildings[p].complete:
			_fail("stuck construction site at %s" % p)
