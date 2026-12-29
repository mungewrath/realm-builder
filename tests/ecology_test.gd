extends SceneTree

# M6.1 ecology tests: seeded wild lairs on the right ground, prey regrowth,
# the hunt chain (wolves → warrens, spiders → goblin dens), den needs —
# migration vs starvation — and the realm gating (no building on wild
# dens; bounties work on any lair, heroes smite only dens of evil). Ends with a long-run sim and
# a headless tick budget with everything running.

var failed := false

func _initialize() -> void:
	_test_seeded_lairs()
	_test_prey_regrowth()
	_test_wolf_hunt_chain()
	_test_predator_appetite()
	_test_spider_chain()
	_test_predator_prey_on_nearest()
	_test_predator_restraint()
	_test_goblin_retaliates()
	_test_wolf_migration()
	_test_starvation()
	_test_prey_migration()
	_test_gating()
	_test_wild_bounty_clear()
	_test_hero_gating()
	_test_hero_hunt_clears_den()
	_test_creatures_reveal_nothing()
	_test_fog_discovery()
	_test_long_run()
	_test_perf_budget()
	print("RESULT: %s" % ["PASS" if not failed else "FAIL"])
	quit(1 if failed else 0)

func _fail(msg: String) -> void:
	failed = true
	print("FAIL: " + msg)

func _make_sim(seed_value: int, fog_on := false):
	var WorldC = load("res://scripts/world.gd").new()
	WorldC.generate(seed_value)
	var sim = load("res://scripts/kingdom.gd").new()
	sim.wild_ecology = true # this is the ecology suite
	sim.attach_world(WorldC)
	sim.building_padding = false
	sim.building_footprints = false # existing fixtures stay 1x1; footprint checks live in sim_test
	sim.unit_collision = false
	if not fog_on:
		sim.set_fog_enabled(false) # deterministic accounting without fog gates
	sim.keep_trickle = 0 # exact gold accounting; trickle has its own check
	sim.heroes_enabled = false # hero hunts would thin the staged warrens
	return sim

func _wild_dens(sim) -> Dictionary:
	var out := {}
	for p in sim.dens:
		if sim.dens[p].get("kind", "goblin_den") != "goblin_den":
			out[p] = sim.dens[p]
	return out

func _dens_of_kind(sim, kind_key: String) -> Array:
	var out := []
	for p in sim.dens:
		if sim.dens[p].get("kind", "") == kind_key:
			out.append(p)
	return out

func _creatures(sim) -> Array:
	var out := []
	for a in sim.agents:
		if a.kind == "creature":
			out.append(a)
	return out

func _count(sim, kind: String) -> int:
	var n := 0
	for a in sim.agents:
		if a.kind == kind:
			n += 1
	return n

func _quiet_wilds(sim) -> void:
	# Freeze regrowth and migration for tests that stage their own dens.
	sim.wild_spawn_chance = 0.0
	sim.wild_respawn_rest_left = 999999

func _site_terrain(sim, site: String) -> int:
	if site == "forest":
		return sim.world.FOREST
	if site == "swamp":
		return sim.world.SWAMP
	if site == "mountain_edge":
		return sim.world.MOUNTAIN
	return sim.world.GRASS

func _test_seeded_lairs() -> void:
	var sim = _make_sim(301)
	var wild := _wild_dens(sim)
	if wild.is_empty():
		_fail("no wild dens seeded")
		return
	var warrens := _dens_of_kind(sim, "rabbit_warren")
	var wolves := _dens_of_kind(sim, "wolf_den")
	if warrens.is_empty() or wolves.is_empty():
		_fail("starting wilds lack a warren or a wolf den: %s" % [wild.keys()])
		return
	for p in wild:
		var row = sim.DEN_KINDS[sim.dens[p].kind]
		var want: int = _site_terrain(sim, row.site)
		if sim.world.get_terrain(p) != want:
			_fail("wild den %s squatting on wrong terrain" % p)
		if Vector2(p).distance_to(Vector2(sim.keep_pos)) < 8:
			_fail("wild den %s too close to the keep" % p)
		for b in sim.buildings:
			if Vector2(b).distance_to(Vector2(p)) < 4:
				_fail("wild den %s too close to a building" % p)
				break
	var home: Vector2i = wolves[0]
	var pack := 0
	for a in _creatures(sim):
		if a.home == home and a.species == "wolf":
			pack += 1
	if pack < 1:
		_fail("wolf den has no wolves")

func _test_prey_regrowth() -> void:
	var sim = _make_sim(303)
	_quiet_wilds(sim)
	var warren: Vector2i = _dens_of_kind(sim, "rabbit_warren")[0]
	sim.dens[warren].food = 0
	var grew := false
	for i in 200:
		sim.update()
		if int(sim.dens[warren].food) > 0:
			grew = true
			break
	if not grew:
		_fail("prey larder never regrew from the land")

func _test_wolf_hunt_chain() -> void:
	# Rabbits → wolves: a hungry pack hunts the warren and hauls the kill
	# home to its own larder.
	var sim = _make_sim(307)
	_quiet_wilds(sim)
	var wolves: Array = _dens_of_kind(sim, "wolf_den")
	var warrens: Array = _dens_of_kind(sim, "rabbit_warren")
	if wolves.is_empty() or warrens.is_empty():
		_fail("chain test lacks its dens")
		return
	var wd: Vector2i = wolves[0]
	var warren: Vector2i = warrens[0]
	# Goblins forage concurrently and muddy den accounting; clear them out
	# (no new musters at this pacing) so only the wolf chain moves stores.
	for a in sim.agents.duplicate():
		if a.kind == "goblin":
			sim.agents.erase(a)
	sim.dens[wd].food = 1
	sim.dens[warren].food = 6
	var saw_hunt := false
	for i in 400:
		sim.update()
		for a in sim.agents:
			if a.kind == "creature" and a.purpose == "hunt":
				saw_hunt = true
		if int(sim.dens[wd].food) > 1:
			break
	if not saw_hunt:
		_fail("wolf pack never stalked its prey")
	if int(sim.dens[wd].food) <= 1:
		_fail("the kill never reached the wolf den's larder")
	if sim.hunts_made < 1:
		_fail("hunt not accounted")

func _test_predator_appetite() -> void:
	# A pack hunts as soon as its larder thins; a starving pack sends a
	# second hunter instead of waiting for the first to return.
	var sim = _make_sim(341)
	_quiet_wilds(sim)
	var wolves: Array = _dens_of_kind(sim, "wolf_den")
	var warrens: Array = _dens_of_kind(sim, "rabbit_warren")
	if wolves.is_empty() or warrens.is_empty():
		_fail("appetite test lacks its dens")
		return
	var wd: Vector2i = wolves[0]
	sim.dens[warrens[0]].food = 8
	var pack := []
	for a in _creatures(sim):
		if a.home == wd and a.species == "wolf":
			pack.append(a)
	if pack.size() < 2:
		_fail("wolf pack too small for appetite test")
		return
	sim.dens[wd].food = sim.PREDATOR_HUNGRY_FOOD
	sim._roll_creature_behavior(pack[0])
	if pack[0].purpose != "hunt":
		_fail("hungry wolf did not set out to hunt")
	sim._roll_creature_behavior(pack[1])
	if pack[1].purpose == "hunt":
		_fail("fed-off pack sent two hunters at the hungry mark")
	sim.dens[wd].food = sim.PREDATOR_STARVING_FOOD
	sim._roll_creature_behavior(pack[1])
	if pack[1].purpose != "hunt":
		_fail("starving pack did not send its second hunter")

func _test_spider_chain() -> void:
	# Goblins → giant spiders: the nest snares a goblin den's stores.
	var sim = _make_sim(309)
	_quiet_wilds(sim)
	sim.den_muster_ticks = 100000 # no new goblins during the window
	sim.den_migrate_ticks = 100000 # the nest must not wander off mid-test
	var gobs: Array = _dens_of_kind(sim, "goblin_den")
	if gobs.is_empty():
		_fail("no goblin den to prey on")
		return
	var gd: Vector2i = gobs[0]
	# The wilderness holds many goblin dens; this test follows one spider's
	# chain, so leave it a single larder to stalk.
	for g in gobs:
		if g != gd:
			sim.dens.erase(g)
	sim.dens[gd].food = 8
	for a in sim.agents.duplicate():
		if a.kind == "goblin":
			sim.agents.erase(a)
	# A forest tile within reach of the goblin den, or the nearest one at all.
	var site := Vector2i(-1, -1)
	var door: Vector2i = sim.den_doorstep(gd, sim.keep_pos)
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			var q: Vector2i = door + Vector2i(dx, dy)
			if sim.world.in_bounds(q) and sim.world.get_terrain(q) == sim.world.FOREST \
					and not sim.dens.has(q) and not sim.buildings.has(q):
				site = q
				break
		if site.x >= 0:
			break
	if site.x < 0:
		var best_d := INF
		for y in sim.world.SIZE_Y:
			for x in sim.world.SIZE_X:
				var q := Vector2i(x, y)
				if sim.world.get_terrain(q) != sim.world.FOREST \
						or sim.dens.has(q) or sim.buildings.has(q):
					continue
				var d := Vector2(q).distance_squared_to(Vector2(door))
				if d < best_d:
					best_d = d
					site = q
	if site.x < 0:
		_fail("no forest tile for the spider nest")
		return
	sim._place_wild_den("spider_den", site)
	var nest: Vector2i = site
	sim.dens[nest].food = 1
	# Live prey elsewhere would tempt the spider off the staged den chain;
	# leave only the nest's own spider so it must raid the goblin stores.
	for a in sim.agents.duplicate():
		if a.kind == "creature" and a.home != nest:
			sim.agents.erase(a)
	var saw_hunt := false
	for i in 400:
		sim.update()
		for a in sim.agents:
			if a.kind == "creature" and a.purpose == "hunt":
				saw_hunt = true
		# Wait out the whole round trip: the strike alone is not supper.
		if sim.dens.has(nest) and int(sim.dens[nest].food) > 1:
			break
	if not saw_hunt:
		_fail("spider never stalked the goblin den")
	if sim.dens.has(gd) and int(sim.dens[gd].food) >= 8:
		_fail("goblin den's stores never raided by the spider")
	if sim.dens.has(nest) and int(sim.dens[nest].food) <= 1:
		_fail("the snared supper never fed the spider nest")

func _test_wolf_migration() -> void:
	# Warrens gone: the pack follows its fallback — toward the farm stores.
	var sim = _make_sim(311)
	_quiet_wilds(sim)
	sim.den_migrate_ticks = 10
	sim.den_muster_ticks = 100000
	var warrens: Array = _dens_of_kind(sim, "rabbit_warren")
	for w in warrens:
		sim.dens.erase(w)
	var wolves: Array = _dens_of_kind(sim, "wolf_den")
	if wolves.is_empty():
		_fail("no wolf den for migration test")
		return
	var wd: Vector2i = wolves[0]
	# The staged fallback only holds if there is no live prey left to chase:
	# clear rival creatures and raiders so the pack must turn to farm stores.
	for a in sim.agents.duplicate():
		if a.kind == "goblin" or a.kind == "bandit":
			sim.agents.erase(a)
		elif a.kind == "creature" and a.home != wd:
			sim.agents.erase(a)
	sim.build_at("farm", sim.keep_pos + Vector2i(1, 1))
	for i in 80:
		sim.update()
		if sim.buildings[sim.keep_pos + Vector2i(1, 1)].complete:
			break
	sim.dens[wd].food = 0
	var migrated := false
	for i in 200:
		sim.update()
		if not sim.dens.has(wd):
			migrated = true
			break
	if not migrated:
		_fail("starving wolf pack never moved on")
		return
	if sim.dens_migrated <= 0:
		_fail("wolf migration not accounted")
	for p in _dens_of_kind(sim, "wolf_den"):
		var row = sim.DEN_KINDS[sim.dens[p].kind]
		var want: int = _site_terrain(sim, row.site)
		if sim.world.get_terrain(p) != want:
			_fail("migrated den squats on wrong terrain")
	for a in sim.agents:
		if a.kind == "creature" and a.species == "wolf" and not sim.dens.has(a.home):
			_fail("wolf still homed to the abandoned den")

func _test_starvation() -> void:
	# A spider nest with no goblin dens left has nowhere to move: it starves
	# out of the wilds, and its nest-mates with it.
	var sim = _make_sim(313)
	_quiet_wilds(sim)
	sim.den_migrate_ticks = 10
	sim.den_muster_ticks = 100000
	var gobs: Array = _dens_of_kind(sim, "goblin_den")
	for g in gobs:
		sim.dens.erase(g)
	for a in sim.agents.duplicate():
		if a.kind == "goblin":
			sim.agents.erase(a)
	var spiders: Array = _dens_of_kind(sim, "spider_den")
	if spiders.is_empty():
		# Regrow one by hand at a far forest tile.
		var site: Vector2i = sim._wild_den_site("spider_den")
		if site.x < 0:
			_fail("no site to stage a spider nest")
			return
		sim._place_wild_den("spider_den", site)
		spiders = _dens_of_kind(sim, "spider_den")
	var nest: Vector2i = spiders[0]
	var nestmates := 0
	for a in _creatures(sim):
		if a.home == nest:
			nestmates += 1
	sim.dens[nest].food = 0
	var starved := false
	for i in 200:
		sim.update()
		if not sim.dens.has(nest):
			starved = true
			break
	if not starved:
		_fail("doomed nest never starved out")
		return
	if sim.dens_starved <= 0:
		_fail("starvation not accounted")
	if _creatures(sim).size() > 0:
		var orphaned := false
		for a in _creatures(sim):
			if a.home == nest:
				orphaned = true
		if orphaned:
			_fail("creatures outlived their starved nest")

func _test_prey_migration() -> void:
	# A grazed-out warren seeks fresh meadows (regrowth off for the test).
	var sim = _make_sim(317)
	_quiet_wilds(sim)
	sim.den_migrate_ticks = 10
	sim.prey_regrow_ticks = 1000000
	var warren: Vector2i = _dens_of_kind(sim, "rabbit_warren")[0]
	sim.dens[warren].food = 0
	# With no rabbits left to graze it back up, the larder stays empty.
	for a in sim.agents.duplicate():
		if a.kind == "creature" and a.home == warren:
			sim.agents.erase(a)
	var migrated := false
	for i in 200:
		sim.update()
		if not sim.dens.has(warren):
			migrated = true
			break
	if not migrated:
		_fail("grazed-out warren never moved on")
		return
	if sim.dens_migrated <= 0:
		_fail("warren migration not accounted")
	for p in _dens_of_kind(sim, "rabbit_warren"):
		if sim.world.get_terrain(p) != sim.world.GRASS:
			_fail("warren migrated off the meadows")

func _test_gating() -> void:
	# The realm does not build on warrens — but any lair can be flagged with
	# a bounty, while the realm's own buildings cannot.
	var sim = _make_sim(319)
	var warren: Vector2i = _dens_of_kind(sim, "rabbit_warren")[0]
	if sim.can_build_at(warren):
		_fail("build allowed on a wild den tile")
	var gold_before: int = sim.gold
	if sim.build_at("house", warren):
		_fail("built over a warren")
	if sim.gold != gold_before:
		_fail("failed build still charged gold")
	if sim.last_event != "Wild beasts den there":
		_fail("wrong blocked-build wording: %s" % sim.last_event)
	if not sim.post_bounty(warren):
		_fail("bounty refused on a wild lair")
	if sim.gold != gold_before - sim.BOUNTY_FEE:
		_fail("bounty fee not charged on a wild lair")
	if not sim.bounties.has(warren):
		_fail("wild lair carries no bounty flag")
	var gold_after_bounty: int = sim.gold
	if sim.post_bounty(sim.keep_pos):
		_fail("bounty posted on the realm's own keep")
	if sim.gold != gold_after_bounty:
		_fail("refused bounty still charged gold")
	# Smite targets stay dens of evil, never a wild lair — even one closer by.
	# (Bandit camps and hag covens are hostile wild lairs, so any of those
	# is a fair target; a warren is not.)
	var nearest = sim._nearest_den(warren)
	if nearest.x < 0 or not sim.is_hostile_den(nearest):
		_fail("smite targeting picked a wild lair")
	if sim.dens[nearest].get("kind", "") == "rabbit_warren":
		_fail("smite targeting picked a rabbit warren")

func _test_wild_bounty_clear() -> void:
	# A flag on a wild lair is a real job: the hero can storm it, the bounty
	# is banked, and the lair's creatures die with it.
	var sim = _make_sim(333)
	_quiet_wilds(sim)
	var warren: Vector2i = _dens_of_kind(sim, "rabbit_warren")[0]
	sim.gold = 100
	if not sim.post_bounty(warren):
		_fail("wild lair refused a bounty")
		return
	var reward: int = int(sim.bounties[warren].reward)
	var AgentC = load("res://scripts/agents.gd")
	var h = AgentC.new()
	h.setup(sim, "hero", sim.den_doorstep(warren, sim.keep_pos))
	h.hero_class = "rogue"
	h.level = 1
	h.max_hp = 10
	h.hp = h.max_hp
	h.home = sim.keep_pos
	h.purpose = AgentC.ASSAULT
	h.quest_den = warren
	h.state = AgentC.ACTING
	h.work_left = 1
	sim.agents.append(h)
	var fell := false
	for i in 60:
		sim.update()
		if not sim.dens.has(warren):
			fell = true
			break
	if not fell:
		_fail("bounty never brought the wild lair down")
		return
	if int(h.pouch) < reward:
		_fail("wild-lair bounty not banked: %d" % h.pouch)
	for a in _creatures(sim):
		if a.home == warren:
			_fail("creatures outlived their cleared lair")
			break

func _test_hero_gating() -> void:
	# A paladin's incentive table must read wild lairs as no smiting matter.
	var sim = _make_sim(321)
	sim._spawn_hero("paladin")
	var pal = null
	for a in sim.agents:
		if a.kind == "hero" and a.hero_class == "paladin":
			pal = a
	if pal == null:
		_fail("paladin not spawned for gating test")
		return
	var scores: Dictionary = sim.hero_goal_scores(pal)
	if scores.has("smite"):
		var expected := 9 # smite_evil weight + the den's level of at least 1
		var top := 1
		for p in sim.dens:
			if sim.is_hostile_den(p):
				top = maxi(top, int(sim.dens[p].level))
		expected = int(sim.HERO_CLASSES.paladin.weights.smite_evil) + top
		if int(scores["smite"]) != expected:
			_fail("smite score polluted by wild lairs: %d vs %d"
				% [scores["smite"], expected])
	elif not _dens_of_kind(sim, "goblin_den").is_empty():
		_fail("smite option missing though dens of evil exist")

func _test_predator_prey_on_nearest() -> void:
	# Wolves prey on wildlife, goblins, or people, whichever is closest.
	var sim = _make_sim(351)
	_quiet_wilds(sim)
	var wolves: Array = _dens_of_kind(sim, "wolf_den")
	if wolves.is_empty():
		_fail("no wolf den for predator prey test")
		return
	var wd: Vector2i = wolves[0]
	sim.dens[wd].food = 0
	# Remove other creatures/goblins noise.
	for a in sim.agents.duplicate():
		if a.kind == "goblin" or (a.kind == "creature" and a.home != wd):
			sim.agents.erase(a)
	# Place a peasant very close and a rabbit den far away.
	var wolf = null
	for a in _creatures(sim):
		if a.home == wd and a.species == "wolf":
			wolf = a
			break
	if wolf == null:
		_fail("no wolf for predator prey test")
		return
	var peasant = load("res://scripts/agents.gd").new()
	peasant.setup(sim, "peasant", wolf.tile() + Vector2i(1, 0))
	peasant.home = sim.keep_pos
	sim.agents.append(peasant)
	sim._roll_creature_behavior(wolf)
	if wolf.purpose != "hunt":
		_fail("hungry wolf did not hunt when prey nearby")
		return
	if wolf.target_agent != peasant:
		_fail("wolf did not pick closest live prey (person)")
		return
	# Bandits are people too: a nearby outlaw is fair game for a hungry pack.
	sim.agents.erase(peasant)
	var AgentC = load("res://scripts/agents.gd")
	var bandit = AgentC.new()
	bandit.setup(sim, "bandit", wolf.tile() + Vector2i(0, 1))
	bandit.home = Vector2i(-1, -1)
	sim.agents.append(bandit)
	wolf.purpose = ""
	wolf.target_agent = null
	wolf.state = AgentC.IDLE
	sim._roll_creature_behavior(wolf)
	if wolf.purpose != "hunt" or wolf.target_agent != bandit:
		_fail("wolf did not pick a nearby bandit as prey")

func _test_predator_restraint() -> void:
	# A predator bites only the quarry it is hunting (or something that hit
	# it), never whatever merely happens to stand beside it.
	var sim = _make_sim(355)
	_quiet_wilds(sim)
	sim.agents.clear()
	var wolves: Array = _dens_of_kind(sim, "wolf_den")
	if wolves.is_empty():
		_fail("no wolf den for restraint test")
		return
	var wd: Vector2i = wolves[0]
	var AgentC = load("res://scripts/agents.gd")
	var wolf = AgentC.new()
	wolf.species = "wolf"
	wolf.setup(sim, "creature", wd)
	wolf.home = wd
	var rabbit = AgentC.new()
	rabbit.species = "rabbit"
	rabbit.setup(sim, "creature", wd + Vector2i(1, 0))
	rabbit.home = wd
	sim.agents.append(wolf)
	sim.agents.append(rabbit)
	wolf.purpose = ""
	wolf.target_agent = null
	var hp0: int = rabbit.hp
	for i in 10:
		sim._combat_step()
	if rabbit.hp < hp0:
		_fail("idle predator struck nearby prey")
	wolf.purpose = AgentC.HUNT
	wolf.target_agent = rabbit
	var struck := false
	for i in 20:
		sim._combat_step()
		if rabbit.hp <= 0 or sim._removals.has(rabbit):
			struck = true
			break
	if not struck:
		_fail("hunting predator never struck its quarry")

func _test_goblin_retaliates() -> void:
	# Goblins do not start fights with beasts, but they fight back once a
	# wolf or owlbear has struck them.
	var sim = _make_sim(357)
	_quiet_wilds(sim)
	sim.agents.clear()
	var wolves: Array = _dens_of_kind(sim, "wolf_den")
	if wolves.is_empty():
		_fail("no wolf den for retaliation test")
		return
	var wd: Vector2i = wolves[0]
	var AgentC = load("res://scripts/agents.gd")
	var wolf = AgentC.new()
	wolf.species = "wolf"
	wolf.setup(sim, "creature", wd)
	wolf.home = wd
	var goblin = AgentC.new()
	goblin.setup(sim, "goblin", wd + Vector2i(1, 0))
	goblin.home = wd
	sim.agents.append(wolf)
	sim.agents.append(goblin)
	wolf.purpose = AgentC.HUNT
	wolf.target_agent = goblin
	var wolf_hp0: int = wolf.hp
	var retaliated := false
	for i in 20:
		sim._combat_step()
		if wolf.hp < wolf_hp0:
			retaliated = true
			break
	if not retaliated:
		_fail("goblin never fought back against a predator")

func _test_hero_hunt_clears_den() -> void:
	# Hunting should meaningfully affect a den and destroy it when no animals remain.
	var sim = _make_sim(353)
	_quiet_wilds(sim)
	var site: Vector2i = sim._wild_den_site("rabbit_warren")
	if site.x < 0:
		_fail("no site for hero hunt clear test")
		return
	sim._place_wild_den("rabbit_warren", site)
	sim.dens[site].food = 0
	# Leave one rabbit.
	var kept = null
	for a in sim.agents.duplicate():
		if a.kind == "creature" and a.home == site:
			if kept == null:
				kept = a
			else:
				sim.agents.erase(a)
	if kept == null:
		_fail("no rabbit to hunt")
		return
	var AgentC = load("res://scripts/agents.gd")
	var h = AgentC.new()
	h.setup(sim, "hero", site)
	h.hero_class = "ranger"
	h.home = sim.keep_pos
	h.target = site
	sim.agents.append(h)
	sim.hero_hunt(h)
	if sim.dens.has(site):
		_fail("hero hunt did not destroy empty den")
	var remains := 0
	for a in sim.agents:
		if a.kind == "creature" and a.home == site and not sim._removals.has(a):
			remains += 1
	if remains > 0:
		_fail("hero hunt left animals in destroyed den")

func _test_creatures_reveal_nothing() -> void:
	# The wild keeps its secrets: wolves and rabbits roam all they like,
	# but only the realm's folk chart the map — goblins and wild creatures
	# reveal nothing.
	var sim = _make_sim(331, true)
	var before: int = sim.tiles_explored
	for i in 400:
		sim.update()
	if sim.tiles_explored != before:
		_fail("wild creatures charted ground: %d -> %d"
			% [before, sim.tiles_explored])
	if _creatures(sim).is_empty():
		_fail("no wild creatures roaming in the reveal test")

func _test_fog_discovery() -> void:	# A roaming hero lights a wild lair up as a landmark of its own kind.
	var sim = _make_sim(323, true)
	var warren: Vector2i = _dens_of_kind(sim, "rabbit_warren")[0]
	if sim.explored_at(warren):
		_fail("warren already charted from the keep")
		return
	var AgentC = load("res://scripts/agents.gd")
	var h = AgentC.new()
	h.setup(sim, "hero", warren)
	h.hero_class = "rogue"
	h.max_hp = 10
	h.hp = h.max_hp
	h.home = sim.keep_pos
	sim.agents.append(h)
	var before: int = sim.landmarks_spotted
	var spotted := false
	for i in 5:
		sim.update()
		# A same-tick neighbour sighting can overwrite the event text, so
		# any landmark discovery wording counts.
		if sim.landmarks_spotted > before and sim.last_event.contains("is spied"):
			spotted = true
			break
	if not spotted:
		_fail("charting the warren raised no landmark")
	if not sim.explored_at(warren):
		_fail("warren ground never charted")

func _test_long_run() -> void:
	# ~10 game years with raids AND ecology on: the realm and the wilds both
	# keep running, nothing wedges, nothing goes negative. Heroes are out —
	# their own suite covers them, and here they would clear the goblin
	# dens long before the window ends.
	var sim = _make_sim(327)
	sim.heroes_enabled = false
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
	var hunts_mid: int = sim.hunts_made
	for i in 2600:
		sim.update()
	if sim.raids_launched == raids_mid:
		_fail("no raids in long run")
	var ecology_moves: int = sim.hunts_made - hunts_mid + sim.dens_migrated \
		+ sim.dens_starved + sim.wild_dens_spawned
	if ecology_moves <= 0:
		_fail("ecology never moved in the long run")
	if sim.pop < 1:
		_fail("total extinction in long run")
	if sim.gold < 0:
		_fail("negative gold in long run")
	for p in sim.dens:
		if int(sim.dens[p].food) < 0 or int(sim.dens[p].gold) < 0:
			_fail("negative den stores at %s" % p)
		if not sim.DEN_KINDS.has(sim.dens[p].get("kind", "")):
			_fail("den with unknown kind at %s" % p)
	var valid_states := ["idle", "to_target", "acting", "returning", "fleeing"]
	for a in sim.agents:
		if not sim.world.in_bounds(a.tile()):
			_fail("agent out of bounds at %s" % a.tile())
		if not valid_states.has(a.state):
			_fail("bad agent state: %s" % a.state)
		if a.state == "acting" and a.work_left < 0:
			_fail("agent stuck acting")
		if a.kind == "creature" and not sim.dens.has(a.home):
			_fail("creature homed to a vanished den at %s" % a.tile())

func _test_perf_budget() -> void:
	# Headless frame-budget check: full economy (raids, heroes, ecology and
	# fog stamping all on) must keep ticking well inside a frame.
	var sim = _make_sim(329, true)
	sim.gold = 10000
	sim.raids_enabled = true
	sim.heroes_enabled = true
	var spots := [
		sim.keep_pos + Vector2i(1, 1), sim.keep_pos + Vector2i(-1, 1),
		sim.keep_pos + Vector2i(1, -1), sim.keep_pos + Vector2i(-1, -1),
	]
	sim.build_at("farm", spots[0])
	sim.build_at("farm", spots[1])
	sim.build_at("house", spots[2])
	sim.build_at("guardhouse", spots[3])
	for i in 200:
		sim.update()
	var ticks := 800
	var t0 := Time.get_ticks_usec()
	for i in ticks:
		sim.update()
	var per_tick_ms := (Time.get_ticks_usec() - t0) / float(ticks) / 1000.0
	print("perf: %.3f ms/tick avg (ecology on, %d agents, %d dens)" \
		% [per_tick_ms, sim.agents.size(), sim.dens.size()])
	# The Pi budget: the whole tick must stay well under one frame (16.6ms);
	# headless timing runs faster than a Pi, so allow generous headroom.
	if per_tick_ms > 12.0:
		_fail("tick budget blown with ecology on: %.2f ms" % per_tick_ms)
