extends SceneTree

func _initialize() -> void:
	var WorldC = load("res://scripts/world.gd").new()
	WorldC.generate(42)
	var sim = load("res://scripts/kingdom.gd").new()
	sim.seed_starting_buildings = false
	sim.wild_ecology = false # exact starting-state accounting; ecology tested separately
	sim.attach_world(WorldC)
	sim.building_padding = false
	sim.building_footprints = false # existing fixtures stay 1x1; footprint checks live in sim_test
	sim.unit_collision = false
	sim.set_fog_enabled(false) # exact starting-state accounting; fog tested separately
	sim.raids_enabled = false # exact starting-state accounting; raids tested separately
	sim.heroes_enabled = false
	sim.keep_trickle = 0 # exact starting-state accounting; trickle checked below
	var failed := false

	if sim.gold != 500 or sim.pop != 5 or sim.pop_cap != 5:
		failed = true
		print("FAIL: bad starting state")
	if sim.agents.size() != 4:
		failed = true
		print("FAIL: starting visible peasants not capped: %d" % sim.agents.size())
	if not sim.buildings.has(sim.keep_pos) or sim.buildings[sim.keep_pos].kind != "castle":
		failed = true
		print("FAIL: keep not placed")

	var spot: Vector2i = sim.keep_pos + Vector2i(1, 1)
	if not sim.can_build_at(spot):
		failed = true
		print("FAIL: grass tile refused")
	if not sim.build_at("house", spot):
		failed = true
		print("FAIL: house build failed")
	if sim.gold != 455:
		failed = true
		print("FAIL: house cost not applied: %d" % sim.gold)
	if sim.buildings[spot].complete or sim.houses != 0 or sim.pop_cap != 5:
		failed = true
		print("FAIL: house should start as a construction site")
	if not _wait_complete(sim, spot, 60):
		failed = true
		print("FAIL: house never finished")
	if sim.houses != 1 or sim.pop_cap != 10:
		failed = true
		print("FAIL: completion accounting: houses=%d cap=%d" % [sim.houses, sim.pop_cap])
	if sim.can_build_at(spot):
		failed = true
		print("FAIL: occupied tile buildable")

	var water: Vector2i = WorldC.find_terrain(2)
	if water.x >= 0 and sim.build_at("farm", water):
		failed = true
		print("FAIL: built on water")

	sim.gold = 0
	var spot2: Vector2i = sim.keep_pos + Vector2i(2, 2)
	if sim.build_at("farm", spot2):
		failed = true
		print("FAIL: bought without gold")
	sim.gold = 50
	if not sim.build_at("farm", spot2):
		failed = true
		print("FAIL: valid farm build refused")
	if not _wait_complete(sim, spot2, 60):
		failed = true
		print("FAIL: farm never finished")

	for i in 40:
		sim.update()
	if sim.pop < 1 or sim.gold < 0:
		failed = true
		print("FAIL: economy out of range: pop=%d gold=%d" % [sim.pop, sim.gold])
	if sim.food_delivered <= 0:
		failed = true
		print("FAIL: no food delivered by labor")
	for a in sim.agents:
		if not WorldC.in_bounds(a.tile()):
			failed = true
			print("FAIL: agent out of bounds at %s" % a.tile())

	# Keep trickle: a broke realm still earns pocket coin, so the player can
	# never be hard-stuck. 5g per minute (60 ticks) at normal pacing.
	var broke = load("res://scripts/kingdom.gd").new()
	broke.seed_starting_buildings = false
	var w2 = load("res://scripts/world.gd").new()
	w2.generate(42)
	broke.attach_world(w2)
	broke.set_fog_enabled(false)
	broke.raids_enabled = false
	broke.heroes_enabled = false
	broke.gold = 0
	var g0: int = broke.gold
	for i in 60:
		broke.update()
	if broke.gold - g0 != 5:
		failed = true
		print("FAIL: keep trickle wrong: %d over 60 ticks" % (broke.gold - g0))
	# With the trickle sped up, a hard-stuck realm recovers buildability.
	broke.keep_trickle_ticks = 2
	var farm := Vector2i(-1, -1)
	var best_d := INF
	for y in w2.SIZE_Y:
		for x in w2.SIZE_X:
			var p := Vector2i(x, y)
			if not broke.can_build_at(p):
				continue
			var d := Vector2(p).distance_squared_to(Vector2(broke.keep_pos))
			if d < best_d:
				best_d = d
				farm = p
	broke.gold = 0
	for i in 30:
		broke.update()
		if broke.gold >= broke.BUILD_COSTS["farm"]:
			break
	if broke.gold < broke.BUILD_COSTS["farm"]:
		failed = true
		print("FAIL: broke realm never dug out: gold=%d" % broke.gold)
	elif not broke.build_at("farm", farm):
		failed = true
		print("FAIL: recovered realm could not build")

	# Building footprints: halls span several tiles, and every structure keeps
	# a two-tile ring of open ground. Construction sites count immediately.
	var expected_sizes := {
		"castle": Vector2i(5, 5),
		"tavern": Vector2i(3, 2),
		"herbalist_grove": Vector2i(3, 2),
		"wizard_tower": Vector2i(2, 3),
		"market": Vector2i(3, 2),
		"shrine": Vector2i(3, 2),
		"blacksmith": Vector2i(3, 2),
		"ranger_hut": Vector2i(3, 2),
		"mead_hall": Vector2i(3, 2),
		"guardhouse": Vector2i(2, 2),
		"training_hall": Vector2i(3, 2),
		"graveyard": Vector2i(3, 2),
		"sewers": Vector2i(1, 1),
		"farm": Vector2i(1, 1),
		"house": Vector2i(1, 1),
	}
	var KingdomC = load("res://scripts/kingdom.gd")
	for kind in expected_sizes:
		if KingdomC.BUILDING_SIZES.get(kind, Vector2i.ZERO) != expected_sizes[kind]:
			failed = true
			print("FAIL: wrong footprint for %s: %s" % [kind, KingdomC.BUILDING_SIZES.get(kind, Vector2i.ZERO)])

	var w4 = load("res://scripts/world.gd").new()
	w4.generate(42)
	var pad = load("res://scripts/kingdom.gd").new()
	pad.wild_ecology = false
	pad.attach_world(w4)
	pad.building_padding = true
	pad.building_footprints = true
	pad.set_fog_enabled(false)
	pad.keep_trickle = 0
	pad.raids_enabled = false
	pad.heroes_enabled = false
	pad.gold = 500
	var castle: Rect2i = pad.building_rect(pad.keep_pos, "castle")
	if castle.size != Vector2i(5, 5) or castle.position != pad.keep_pos - Vector2i(2, 2):
		failed = true
		print("FAIL: keep footprint not centred 5x5: %s" % castle)
	# The castle occupies its 5x5; its outer 9x9 square is all padding.
	for y in range(castle.position.y - 2, castle.position.y + castle.size.y + 2):
		for x in range(castle.position.x - 2, castle.position.x + castle.size.x + 2):
			var q := Vector2i(x, y)
			if castle.has_point(q):
				if pad.can_build_at(q):
					failed = true
					print("FAIL: built on the keep footprint at %s" % q)
				elif pad.build_block_reason(q) != "Something already stands there":
					failed = true
					print("FAIL: wrong footprint reason: %s" % pad.build_block_reason(q))
			else:
				if pad.can_build_at(q):
					failed = true
					print("FAIL: built in the keep's padding ring at %s" % q)
				elif pad.build_block_reason(q) != "Leave a two-tile gap between buildings":
					failed = true
					print("FAIL: wrong padding reason: %s" % pad.build_block_reason(q))

	# The grove and ranger hut may root in forest or marsh; other halls
	# require grass.
	var w5 = load("res://scripts/world.gd").new()
	w5.generate(42)
	w5.tiles.fill(w5.GRASS) # deterministic empty canvas for footprint geometry
	var layout = load("res://scripts/kingdom.gd").new()
	layout.wild_ecology = false
	layout.attach_world(w5)
	layout.building_padding = true
	layout.building_footprints = true
	layout.set_fog_enabled(false)
	layout.keep_trickle = 0
	layout.raids_enabled = false
	layout.heroes_enabled = false
	layout.gold = 500
	var grove := Vector2i(8, 8)
	w5.set_terrain(grove, w5.FOREST)
	w5.set_terrain(grove + Vector2i(1, 0), w5.SWAMP)
	w5.set_terrain(grove + Vector2i(2, 0), w5.FOREST)
	w5.set_terrain(grove + Vector2i(0, 1), w5.GRASS)
	w5.set_terrain(grove + Vector2i(1, 1), w5.FOREST)
	w5.set_terrain(grove + Vector2i(2, 1), w5.SWAMP)
	if layout.can_build_at(grove, "house"):
		failed = true
		print("FAIL: ordinary hall allowed on wild grove ground")
	if not layout.can_build_at(grove, "herbalist_grove"):
		failed = true
		print("FAIL: grove refused on mixed forest/marsh")
	elif not layout.build_at("herbalist_grove", grove):
		failed = true
		print("FAIL: grove build failed")
	else:
		for q in layout.building_tiles(grove, "herbalist_grove"):
			if layout.building_origin_at(q) != grove:
				failed = true
				print("FAIL: grove footprint not occupied at %s" % q)
		var beside_grove: Vector2i = grove + Vector2i(3, 0)
		if layout.can_build_at(beside_grove, "tavern"):
			failed = true
			print("FAIL: built in the grove's two-tile padding")
		elif layout.build_block_reason(beside_grove, "tavern") != "Leave a two-tile gap between buildings":
			failed = true
			print("FAIL: wrong grove padding reason: %s" % layout.build_block_reason(beside_grove, "tavern"))
		var tavern: Vector2i = grove + Vector2i(5, 0)
		if not layout.can_build_at(tavern, "tavern"):
			failed = true
			print("FAIL: valid 3x2 tavern refused")
		elif not layout.build_at("tavern", tavern):
			failed = true
			print("FAIL: 3x2 tavern build failed")
		else:
			if layout.building_rect(tavern, "tavern").size != Vector2i(3, 2):
				failed = true
				print("FAIL: tavern footprint wrong")
			if layout.building_origin_at(tavern + Vector2i(2, 1)) != tavern:
				failed = true
				print("FAIL: tavern's far tile not occupied")
			if layout.can_build_at(tavern + Vector2i(0, 2), "house"):
				failed = true
				print("FAIL: built directly below the tavern footprint")
	# The ranger hut shares the grove's wild-ground allowance.
	var ranger := Vector2i(15, 12)
	w5.set_terrain(ranger, w5.FOREST)
	w5.set_terrain(ranger + Vector2i(1, 0), w5.SWAMP)
	if layout.can_build_at(ranger, "house"):
		failed = true
		print("FAIL: house allowed on the ranger hut's wild ground")
	if not layout.can_build_at(ranger, "ranger_hut"):
		failed = true
		print("FAIL: ranger hut refused on forest/marsh")
	elif not layout.build_at("ranger_hut", ranger):
		failed = true
		print("FAIL: ranger hut build failed on wild ground")

	# Unit/building occupancy: walls block travel, friendly workers step
	# inside, hostiles stay at the door, and demolition ejects occupants.
	var w6 = load("res://scripts/world.gd").new()
	w6.generate(42)
	w6.tiles.fill(w6.GRASS)
	var occ = load("res://scripts/kingdom.gd").new()
	occ.seed_starting_buildings = false
	occ.wild_ecology = false
	occ.raids_enabled = false
	occ.heroes_enabled = false
	occ.keep_trickle = 0
	occ.attach_world(w6)
	occ.set_fog_enabled(false)
	occ.gold = 500
	occ.agents.clear()
	occ.collector = null
	var AgentC = load("res://scripts/agents.gd")
	var farmer = AgentC.new()
	farmer.setup(occ, "peasant", occ.keep_pos + Vector2i(-6, 0))
	farmer.home = occ.keep_pos
	farmer.speed = 3.0
	occ.agents.append(farmer)
	var col_farm: Vector2i = occ.keep_pos + Vector2i(5, 0)
	if not occ.build_at("farm", col_farm):
		failed = true
		print("FAIL: collision farm build refused")
	else:
		occ.complete_building(col_farm)
		var pth: Array = occ.path_for(farmer, col_farm)
		if pth.is_empty():
			failed = true
			print("FAIL: no path to farm approach")
		for t in pth:
			if occ.building_origin_at(t).x >= 0:
				failed = true
				print("FAIL: path crossed a building tile at %s" % t)
		farmer.assign(col_farm, AgentC.FARM)
		var waited_at_door := false
		var near_last := false
		var door_ok := true
		for i in 60:
			farmer.update()
			if farmer.inside == col_farm:
				if not near_last:
					door_ok = false
				break
			near_last = occ.near_building(farmer, col_farm, 1)
			if near_last:
				waited_at_door = true
		if not door_ok or not waited_at_door:
			failed = true
			print("FAIL: farmer did not wait a tick at the doorstep")
		if farmer.inside != col_farm or farmer.tile() != col_farm:
			failed = true
			print("FAIL: farmer did not enter the farm (inside=%s)" % farmer.inside)
		if not occ.agents_inside(col_farm).has(farmer):
			failed = true
			print("FAIL: building occupant listing missed the farmer")
		occ.demolish_building(col_farm)
		if farmer.inside.x >= 0:
			failed = true
			print("FAIL: demolished farm kept its occupant inside")
		if not w6.is_walkable(farmer.tile()) \
				or occ.building_origin_at(farmer.tile()).x >= 0:
			failed = true
			print("FAIL: ejected farmer landed on blocked ground at %s" % farmer.tile())
		if farmer.state != AgentC.IDLE:
			failed = true
			print("FAIL: ejected farmer did not reset to idle")
		if not farmer.snap_visual:
			failed = true
			print("FAIL: ejected farmer would interpolate out of the building")
		if Vector2(farmer.tile()).distance_to(Vector2(col_farm)) > 1.5:
			failed = true
			print("FAIL: ejected farmer spawned more than one tile from the building")
	# New units leave a multi-tile building from its own doorstep even when
	# the ground beside the origin tile is blocked.
	var gh: Vector2i = occ.keep_pos + Vector2i(-12, -12)
	if not occ.build_at("guardhouse", gh):
		failed = true
		print("FAIL: spawn-adjacency guardhouse build refused")
	else:
		occ.complete_building(gh)
		var gh_rect: Rect2i = occ.building_rect(gh, "guardhouse")
		for q in [gh + Vector2i(-1, -1), gh + Vector2i(0, -1),
				gh + Vector2i(1, -1), gh + Vector2i(-1, 0),
				gh + Vector2i(-1, 1)]:
			w6.set_terrain(q, w6.WATER)
		var spawn_t: Vector2i = occ.free_spawn_tile(gh)
		if not gh_rect.grow(1).has_point(spawn_t) \
				or gh_rect.has_point(spawn_t):
			failed = true
			print("FAIL: spawn tile %s is not beside the building" % spawn_t)
		# Entry, one full activity tick, then a separate exit tick.
		var worker = AgentC.new()
		worker.setup(occ, "peasant", spawn_t)
		worker.home = occ.keep_pos
		worker.speed = 1.0
		occ.agents.append(worker)
		worker.assign(gh, AgentC.COLLECT)
		var entry_tick := -1
		var activity_ok := false
		var exit_ok := false
		for i in 20:
			worker.update()
			if entry_tick < 0 and worker.inside == gh:
				entry_tick = i
				if worker.state != AgentC.ACTING \
						or worker.work_left != 1:
					failed = true
					print("FAIL: entering tick started activity early")
			elif entry_tick >= 0 and worker.inside == gh:
				if i == entry_tick + 1:
					if worker.state == AgentC.RETURNING \
							and worker.exit_pending.x >= 0:
						activity_ok = true
					else:
						failed = true
						print("FAIL: activity did not finish inside")
			elif entry_tick >= 0 and worker.inside.x < 0:
				if i != entry_tick + 2 or not activity_ok:
					failed = true
					print("FAIL: exit did not take its own tick")
				elif not gh_rect.grow(1).has_point(worker.tile()) \
						or gh_rect.has_point(worker.tile()):
					failed = true
					print("FAIL: exit landed away from the doorway")
				else:
					exit_ok = true
				break
		if entry_tick < 0 or not exit_ok:
			failed = true
			print("FAIL: worker did not complete enter/act/exit cycle")
	# Monsters obey building footprints too, including stale paths that were
	# planned before a structure went up.
	var stale_start: Vector2i = occ.keep_pos + Vector2i(12, 10)
	var stale_block: Vector2i = occ.keep_pos + Vector2i(14, 10)
	var stale_end: Vector2i = occ.keep_pos + Vector2i(16, 10)
	if not occ.build_at("house", stale_block):
		failed = true
		print("FAIL: stale-path house build refused")
	else:
		var goblin = AgentC.new()
		goblin.setup(occ, "goblin", stale_start)
		goblin.speed = 1.0
		occ.agents.append(goblin)
		goblin.assign(stale_end, AgentC.WANDER)
		goblin.path = [stale_block, stale_end]
		var crossed := false
		for i in 30:
			goblin.update()
			if occ.building_origin_at(goblin.tile()).x >= 0:
				crossed = true
				break
			for step in goblin.path:
				if occ.building_origin_at(step).x >= 0:
					crossed = true
					break
			if crossed or goblin.tile() == stale_end:
				break
		if crossed:
			failed = true
			print("FAIL: monster walked through a building footprint")
		if goblin.tile() != stale_end:
			failed = true
			print("FAIL: monster did not reroute around the building")
	# Two outsiders may not share a tile: a blocked step reroutes around.
	var a_tile: Vector2i = occ.keep_pos + Vector2i(-10, -10)
	var b_tile: Vector2i = a_tile + Vector2i(1, 0)
	var dest_tile: Vector2i = a_tile + Vector2i(2, 0)
	var walker = AgentC.new()
	walker.setup(occ, "peasant", a_tile)
	walker.pos = Vector2(a_tile) + Vector2(0.5, 0.5)
	walker.speed = 10.0
	walker.state = AgentC.IDLE
	walker.purpose = ""
	walker.path = [b_tile, dest_tile]
	walker.target = dest_tile
	walker.move_dest = dest_tile
	occ.agents.append(walker)
	var sitter = AgentC.new()
	sitter.setup(occ, "peasant", b_tile)
	sitter.pos = Vector2(b_tile) + Vector2(0.5, 0.5)
	sitter.inside = Vector2i(-1, -1)
	occ.agents.append(sitter)
	walker.path = [b_tile, dest_tile]
	walker._walk()
	if walker.tile() != dest_tile:
		failed = true
		print("FAIL: walker did not route around an occupied tile: %s" % walker.tile())
	if walker.tile() == sitter.tile():
		failed = true
		print("FAIL: two outside units share a tile")
	# Hostile units stop at the wall and never enter.
	var col_house: Vector2i = occ.keep_pos + Vector2i(-5, 0)
	if not occ.build_at("house", col_house):
		failed = true
		print("FAIL: collision house build refused")
	else:
		occ.complete_building(col_house)
		var raider = AgentC.new()
		raider.setup(occ, "goblin", occ.keep_pos + Vector2i(-10, 0))
		raider.home = occ.keep_pos + Vector2i(-12, -12)
		raider.speed = 6.0
		occ.agents.append(raider)
		raider.assign(col_house, AgentC.RAID)
		for i in 30:
			raider.update()
			if raider.state == AgentC.ACTING:
				break
		if raider.inside.x >= 0 or raider.tile() == col_house:
			failed = true
			print("FAIL: goblin entered a building")
		if not raider.adjacent_to(col_house):
			failed = true
			print("FAIL: goblin raider did not reach the doorstep at %s" % raider.tile())
		if occ.enter_building(raider, col_house):
			failed = true
			print("FAIL: hostile entered a building directly")
	# A siege held off by goblins must keep trying to close in once a
	# doorstep tile opens instead of waiting forever out of range.
	var den: Vector2i = occ.keep_pos + Vector2i(-14, 14)
	occ._place_goblin_den(den)
	occ.dens[den].hp = 999
	var blockers := []
	var den_guard = AgentC.new()
	den_guard.setup(occ, "goblin", den)
	den_guard.pos = Vector2(den) + Vector2(0.5, 0.5)
	den_guard.home = den
	occ.agents.append(den_guard)
	blockers.append(den_guard)
	for d in w6.DIRS_ALL:
		var q: Vector2i = den + d
		var gob = AgentC.new()
		gob.setup(occ, "goblin", q)
		gob.pos = Vector2(q) + Vector2(0.5, 0.5)
		gob.home = den
		occ.agents.append(gob)
		blockers.append(gob)
	var warrior = AgentC.new()
	warrior.setup(occ, "hero", den + Vector2i(8, 0))
	warrior.hero_class = "warrior"
	warrior.home = occ.keep_pos
	warrior.speed = 10.0
	warrior.quest_den = den
	occ.agents.append(warrior)
	warrior.assign(occ.den_assault_tile(den, warrior.tile(), warrior),
		AgentC.ASSAULT)
	for i in 80:
		warrior.update()
	if warrior.adjacent_to(den):
		failed = true
		print("FAIL: siege closed in while every approach was held")
	var blocker = blockers[1]
	blockers.remove_at(1)
	occ.agents.erase(blocker)
	for i in 120:
		warrior.update()
		if warrior.state == AgentC.ACTING and warrior.adjacent_to(den):
			break
	if not warrior.adjacent_to(den):
		failed = true
		print("FAIL: hero stayed out of siege range at %s" % warrior.tile())
	if not w6.is_walkable(warrior.tile()) \
			or occ.building_origin_at(warrior.tile()).x >= 0:
		failed = true
		print("FAIL: hero siege tile is blocked at %s" % warrior.tile())

	# Event log scrollback: every announcement is recorded with a monotonic
	# id and timestamp, and the ring is capped.
	var logsim = load("res://scripts/kingdom.gd").new()
	logsim.seed_starting_buildings = false
	logsim.wild_ecology = false
	logsim.raids_enabled = false
	logsim.heroes_enabled = false
	var w3 = load("res://scripts/world.gd").new()
	w3.generate(42)
	logsim.attach_world(w3)
	var log_before: int = logsim.event_log.size()
	logsim.last_event = "Test event A"
	logsim.update()
	logsim.last_event = "Test event B"
	if logsim.event_log.size() != log_before + 2:
		failed = true
		print("FAIL: event log missed announcements")
	elif logsim.event_log[-1].text != "Test event B":
		failed = true
		print("FAIL: event log kept the wrong last entry")
	elif int(logsim.event_log[-1].id) <= int(logsim.event_log[-2].id):
		failed = true
		print("FAIL: event log ids not monotonic")
	for i in logsim.EVENT_LOG_MAX + 20:
		logsim.last_event = "spam %d" % i
	if logsim.event_log.size() != logsim.EVENT_LOG_MAX:
		failed = true
		print("FAIL: event log not capped at %d (%d)" \
			% [logsim.EVENT_LOG_MAX, logsim.event_log.size()])

	print("RESULT: %s (gold=%d pop=%d/%d farms=%d houses=%d delivered=%d)" % ["PASS" if not failed else "FAIL", sim.gold, sim.pop, sim.pop_cap, sim.farms, sim.houses, sim.food_delivered])
	quit(1 if failed else 0)

func _wait_complete(sim, p: Vector2i, limit: int) -> bool:
	for i in limit:
		if sim.buildings[p].complete:
			return true
		sim.update()
	return sim.buildings[p].complete
