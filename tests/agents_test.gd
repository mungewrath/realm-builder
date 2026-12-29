extends SceneTree

# M2 agent tests: construction completion accounting, tax rounds,
# delivery sums, long-run deadlock check.

var failed := false

func _initialize() -> void:
	_test_construction()
	_test_demolish()
	_test_tax_round()
	_test_delivery_accounting()
	_test_population_abstraction()
	_test_pop_growth()
	_test_shortage_churn()
	_test_minimum_peasant()
	_test_repair_jobs()
	_test_flee_thresholds()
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
	sim.wild_ecology = false # exact accounting; ecology has its own suite
	sim.attach_world(WorldC)
	sim.building_padding = false
	sim.building_footprints = false # existing fixtures stay 1x1; footprint checks live in sim_test
	sim.unit_collision = false
	sim.set_fog_enabled(false) # build/gating accounting without fog gates
	sim.keep_trickle = 0 # exact gold accounting; trickle has its own check
	# These tests assert exact economy accounting; goblin raids (M3) would
	# raze buildings mid-test. Raid dynamics get their own suite. Heroes
	# (M4) get one too — warriors from the training hall would muddy counts.
	sim.raids_enabled = false
	sim.heroes_enabled = false
	return sim

func _test_construction() -> void:
	var sim = _make_sim(7)
	var p: Vector2i = sim.keep_pos + Vector2i(1, 1)
	sim.build_at("house", p)
	if sim.buildings[p].complete:
		_fail("construction site complete on placement")
	var gold_after_build: int = sim.gold
	for i in 100:
		sim.update()
		if sim.buildings[p].complete:
			break
	if not sim.buildings[p].complete:
		_fail("house never completed")
		return
	if sim.houses != 1 or sim.pop_cap != 10:
		_fail("completion accounting: houses=%d cap=%d" % [sim.houses, sim.pop_cap])
	if sim.gold != gold_after_build:
		_fail("completion changed gold")
	if sim.buildings[p].tax != 0:
		_fail("brand-new house already taxed")

func _test_demolish() -> void:
	var sim = _make_sim(43)
	sim.gold = 200
	var farm: Vector2i = sim.keep_pos + Vector2i(1, 1)
	if not sim.build_at("farm", farm):
		_fail("farm site not placed for demolition")
		return
	for i in 80:
		sim.update()
		if sim.buildings.has(farm) and sim.buildings[farm].complete:
			break
	if not (sim.buildings.has(farm) and sim.buildings[farm].complete):
		_fail("farm never finished for demolition")
		return
	if sim.farms != 1:
		_fail("farm count before demolition: %d" % sim.farms)
	if not sim.demolish_building(farm):
		_fail("friendly farm refused demolition")
	if sim.buildings.has(farm) or sim.farms != 0:
		_fail("demolition did not remove farm: farms=%d" % sim.farms)
	if sim.buildings_demolished != 1:
		_fail("demolition not counted")
	if sim.demolish_building(sim.keep_pos):
		_fail("Palace was demolished")
	if not sim.buildings.has(sim.keep_pos):
		_fail("Palace vanished after refused demolition")

	var house: Vector2i = sim.keep_pos + Vector2i(2, 2)
	if not sim.build_at("house", house):
		_fail("house site not placed")
		return
	if not sim.demolish_building(house):
		_fail("construction site refused demolition")
	if sim.buildings.has(house) or sim.houses != 0:
		_fail("demolished site changed house count: %d" % sim.houses)

func _test_tax_round() -> void:
	var sim = _make_sim(11)
	var h1: Vector2i = sim.keep_pos + Vector2i(1, 1)
	var h2: Vector2i = sim.keep_pos + Vector2i(-1, 1)
	sim.build_at("house", h1)
	sim.build_at("house", h2)
	for i in 100:
		sim.update()
		if sim.buildings[h1].complete and sim.buildings[h2].complete:
			break
	if not (sim.buildings[h1].complete and sim.buildings[h2].complete):
		_fail("houses never completed")
		return
	sim.update()
	sim.update()
	if sim.collector == null:
		_fail("no collector after houses built")
		return
	# Pin the collector home and idle so the next round is fully observable.
	var c = sim.collector
	c.state = "idle"
	c.pouch = 0
	c.round_list = []
	c.pos = Vector2(sim.keep_pos) + Vector2(0.5, 0.5)
	c.path = []
	sim.buildings[h1].tax = 7
	sim.buildings[h2].tax = 7
	var gold_before: int = sim.gold
	var collected_before: int = sim.tax_collected
	var deposited_before: int = sim.tax_deposited
	# One full round: out to the houses, back, deposit.
	for i in 100:
		sim.update()
		if c.state == "idle" and c.tile() == sim.keep_pos and c.pouch == 0:
			break
	if c.pouch != 0 or c.state != "idle" or c.tile() != sim.keep_pos:
		_fail("collector never finished the round (state=%s pouch=%d)" % [c.state, c.pouch])
	var collected: int = sim.tax_collected - collected_before
	var deposited: int = sim.tax_deposited - deposited_before
	if deposited != collected:
		_fail("collected vs deposited mismatch: %d vs %d" % [collected, deposited])
	if collected < 14:
		_fail("collector collected too little: %d" % collected)
	if sim.gold != gold_before + deposited:
		_fail("gold accounting mismatch")
	# Rounds keep running on natural accrual; gold invariant must hold at any instant.
	var deposited_then: int = sim.tax_deposited
	for i in 100:
		sim.update()
	if sim.tax_deposited <= deposited_then:
		_fail("tax rounds stalled")
	for h in [h1, h2]:
		var t: int = sim.buildings[h].tax
		if t < 0 or t > sim.HOUSE_TAX_CAP:
			_fail("tax outside cap bounds: %d" % t)
	if sim.gold != gold_before + (sim.tax_deposited - deposited_before):
		_fail("gold accounting mismatch after accrual")

func _test_delivery_accounting() -> void:
	var sim = _make_sim(13)
	var f1: Vector2i = sim.keep_pos + Vector2i(1, 1)
	var f2: Vector2i = sim.keep_pos + Vector2i(-1, 1)
	sim.build_at("farm", f1)
	sim.build_at("farm", f2)
	for i in 60:
		sim.update()
		if sim.buildings[f1].complete and sim.buildings[f2].complete:
			break
	for i in 300:
		sim.update()
	if sim.deliveries < 5:
		_fail("too few deliveries: %d" % sim.deliveries)
	if sim.food_delivered != sim.deliveries * sim.FARM_CARRY:
		_fail("delivery sum mismatch: %d vs %d" % [sim.food_delivered, sim.deliveries * sim.FARM_CARRY])
	if sim.farms != 2:
		_fail("farm count wrong")
	if sim.pop < 1:
		_fail("pop extinct in delivery test")

func _test_population_abstraction() -> void:
	# Population funds heroes and growth, but only a small visible workforce
	# ever walks the map.
	var sim = _make_sim(37)
	sim.pop = 40
	sim._sync_peasants()
	if sim._peasant_count() != sim.PEASANT_AGENT_CAP:
		_fail("visible peasants not capped: %d" % sim._peasant_count())
	sim.pop = 2
	sim._sync_peasants()
	if sim._peasant_count() != 2:
		_fail("visible peasants should shrink with population: %d"
			% sim._peasant_count())
	sim.pop = 20
	if sim.hero_cap() != 4:
		_fail("abstract population should still fund heroes: cap=%d"
			% sim.hero_cap())

func _test_pop_growth() -> void:
	# Growth = delivered rations + provisions headroom; declines need shortage.
	var sim = _make_sim(31)
	var f1: Vector2i = sim.keep_pos + Vector2i(1, 1)
	sim.build_at("farm", f1)
	for i in 60:
		sim.update()
		if sim.buildings[f1].complete:
			break
	if not sim.buildings[f1].complete:
		_fail("farm never completed in growth test")
		return
	# Make room: one farm feeds five, pop is five — drop one villager.
	sim.agents.pop_back()
	sim.pop -= 1
	for i in 400:
		sim.update()
	if sim.pop != 5:
		_fail("pop should regrow to capacity: %d" % sim.pop)
	# Overcrowding beyond capacity sheds people slowly, never below 1.
	sim.pop = 6
	sim.shortage_grace = 5
	for i in 400:
		sim.update()
	if sim.pop < 1 or sim.pop > 5:
		_fail("pop outside capacity bounds under shortage: %d" % sim.pop)

func _test_shortage_churn() -> void:
	# Regression: sites used to reset progress every time a builder was culled
	# (formerly by starvation, now by shortage), so farms never finished.
	# Progress must persist and builders must be culled last.
	var sim = _make_sim(29)
	var sites := [
		sim.keep_pos + Vector2i(1, 1),
		sim.keep_pos + Vector2i(-1, 1),
		sim.keep_pos + Vector2i(1, -1),
	]
	for p in sites:
		sim.build_at("farm", p)
	sim.shortage_grace = 2
	for i in 200:
		sim.update()
	for p in sites:
		if not sim.buildings[p].complete:
			_fail("site at %s never finished despite churn (progress=%d)" % [p, sim.buildings[p].progress])
	if sim.food_delivered <= 0:
		_fail("no deliveries after churn recovery")
	if sim.pop < 1:
		_fail("pop extinct in churn test")
	for p in sim.buildings:
		if not sim.buildings[p].complete:
			_fail("stuck construction site at %s" % p)

func _test_minimum_peasant() -> void:
	# The realm never loses its last pair of hands: an empty population or a
	# warband camped on the keep must not leave the capital unstaffed.
	var sim = _make_sim(59)
	var AgentC = load("res://scripts/agents.gd")
	sim.agents.clear()
	sim.pop = 0
	sim._sync_peasants()
	if sim._peasant_count() < 1:
		_fail("no peasant emerged with an empty population")
		return
	# A threatened keep still gets its minimum worker, but no more are sent
	# into the warband's reach.
	sim.agents.clear()
	sim.pop = 4
	var g = AgentC.new()
	g.setup(sim, "goblin", sim.keep_pos + Vector2i(1, 0))
	g.home = sim.dens.keys()[0]
	g.hp = 99
	g.max_hp = 99
	sim.agents.append(g)
	sim._sync_peasants()
	if sim._peasant_count() != 1:
		_fail("threatened keep did not keep its minimum peasant: %d"
			% sim._peasant_count())
	# Once the threat is gone the rest of the visible workforce returns.
	sim.agents.erase(g)
	sim._sync_peasants()
	if sim._peasant_count() != mini(sim.pop, sim.PEASANT_AGENT_CAP):
		_fail("peasant workforce did not recover after the threat left: %d"
			% sim._peasant_count())

func _test_repair_jobs() -> void:
	# Damaged buildings are repaired by peasants, but a new construction site
	# always comes first.
	var sim = _make_sim(53)
	sim.agents.clear()
	var farm: Vector2i = sim.keep_pos + Vector2i(1, 1)
	var max_hp: int = sim.building_max_hp("farm")
	sim.buildings[farm] = {"kind": "farm", "complete": true, "tax": 0,
		"progress": sim.BUILD_WORK_TICKS, "hp": 10, "max_hp": max_hp}
	var AgentC = load("res://scripts/agents.gd")
	var p = AgentC.new()
	p.setup(sim, "peasant", sim.keep_pos)
	p.home = sim.keep_pos
	p.state = AgentC.IDLE
	sim.agents.append(p)
	var site: Vector2i = sim.keep_pos + Vector2i(-1, 1)
	sim.buildings[site] = {"kind": "house", "complete": false, "tax": 0,
		"progress": 0, "hp": sim.building_max_hp("house"),
		"max_hp": sim.building_max_hp("house")}
	sim._assign_jobs()
	if p.purpose != AgentC.BUILD:
		_fail("peasant repaired before a new site was raised: %s" % p.purpose)
	sim.buildings.erase(site)
	p.state = AgentC.IDLE
	p.purpose = ""
	p.path = []
	sim._assign_jobs()
	if p.purpose != AgentC.REPAIR or p.target != farm:
		_fail("peasant did not take the repair job: %s at %s"
			% [p.purpose, p.target])
	for i in 120:
		sim.update()
		if int(sim.buildings[farm].hp) >= int(sim.buildings[farm].max_hp):
			break
	if int(sim.buildings[farm].hp) != int(sim.buildings[farm].max_hp):
		_fail("damaged farm never repaired: %d / %d"
			% [int(sim.buildings[farm].hp), int(sim.buildings[farm].max_hp)])
	if sim.repairs_done < 1:
		_fail("completed repair not counted")
	# Repairs slow to emergency patching while an enemy is close.
	sim.buildings[farm].hp = 10
	var g = AgentC.new()
	g.setup(sim, "goblin", sim.keep_pos)
	g.home = sim.dens.keys()[0]
	g.hp = 99
	g.max_hp = 99
	sim.agents.append(g)
	if sim._nearest_free_repair(sim.keep_pos) != farm:
		_fail("peasants refused to attempt emergency repairs")
	var before: int = int(sim.buildings[farm].hp)
	for i in sim.REPAIR_THREAT_EVERY - 1:
		if sim.tick_repair(farm):
			_fail("emergency repair finished while a hostile stood by")
	if int(sim.buildings[farm].hp) != before:
		_fail("emergency patch landed too quickly under threat")
	if sim.tick_repair(farm):
		_fail("emergency repair finished while a hostile stood by")
	if int(sim.buildings[farm].hp) != before + sim.REPAIR_THREAT_AMOUNT:
		_fail("emergency patch did not land on its slow cadence")
	# A fleeing worker must release the repair claim for the idle workforce.
	sim.agents.erase(g)
	var fleeing = AgentC.new()
	fleeing.setup(sim, "peasant", sim.keep_pos + Vector2i(2, 2))
	fleeing.home = sim.keep_pos
	fleeing.purpose = AgentC.REPAIR
	fleeing.target = farm
	fleeing.state = AgentC.FLEEING
	sim.agents.append(fleeing)
	if sim._nearest_free_repair(sim.keep_pos) != farm:
		_fail("fleeing worker kept a repair claim")
	p.state = AgentC.IDLE
	p.purpose = ""
	p.path = []
	sim._assign_jobs()
	if p.purpose != AgentC.REPAIR or p.target != farm:
		_fail("idle peasant did not take over a fleeing worker's repair")
	# A failed path must not count as arrival and patch a building from afar.
	var cut = _make_sim(53)
	cut.unit_collision = true
	var unreachable: Vector2i = cut.keep_pos + Vector2i(8, 0)
	cut.buildings[unreachable] = {"kind": "farm", "complete": true, "tax": 0,
		"progress": cut.BUILD_WORK_TICKS, "hp": 1, "max_hp": max_hp}
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			if dx == 0 and dy == 0:
				continue
			cut.world.set_terrain(unreachable + Vector2i(dx, dy),
				cut.world.MOUNTAIN)
	var stranded = AgentC.new()
	stranded.setup(cut, "peasant", cut.keep_pos)
	stranded.home = cut.keep_pos
	cut.agents.append(stranded)
	if stranded.assign(unreachable, AgentC.REPAIR):
		_fail("unreachable repair was assigned")
	if stranded.state != AgentC.IDLE or stranded.purpose != "":
		_fail("unreachable repair left the worker acting")
	var afar_hp: int = int(cut.buildings[unreachable].hp)
	for i in 5:
		cut.update()
	if int(cut.buildings[unreachable].hp) != afar_hp:
		_fail("unreachable repair patched a building from afar")

func _test_flee_thresholds() -> void:
	# Each fighter's breaking point is varied by a stable nerve roll rather
	# than following one fixed threshold for every monster and hero.
	var sim = _make_sim(67)
	var AgentC = load("res://scripts/agents.gd")
	var goblin = AgentC.new()
	goblin.setup(sim, "goblin", sim.keep_pos)
	goblin.home = sim.dens.keys()[0]
	goblin.flee_nerve = -1.0
	var monster_low: int = goblin.flee_threshold()
	goblin.flee_nerve = 1.0
	var monster_high: int = goblin.flee_threshold()
	if monster_low == monster_high:
		_fail("monster flee threshold never varied: %d" % monster_low)
	var hero = AgentC.new()
	hero.setup(sim, "hero", sim.keep_pos)
	hero.hero_class = "warrior"
	hero.max_hp = 12
	hero.hp = hero.max_hp
	hero.flee_nerve = -1.0
	var hero_low: int = hero.flee_threshold()
	hero.flee_nerve = 1.0
	var hero_high: int = hero.flee_threshold()
	if hero_low >= hero_high:
		_fail("hero flee threshold did not rise with nerve: %d -> %d" \
			% [hero_low, hero_high])
	if hero_low < 1 or hero_high >= hero.max_hp:
		_fail("hero flee threshold outside healthy bounds: %d..%d" \
			% [hero_low, hero_high])

func _test_long_run() -> void:
	var sim = _make_sim(17)
	var spots := [
		sim.keep_pos + Vector2i(1, 1),
		sim.keep_pos + Vector2i(-1, 1),
		sim.keep_pos + Vector2i(1, -1),
		sim.keep_pos + Vector2i(-1, -1),
	]
	sim.gold = 2 * sim.BUILD_COSTS["farm"] + 2 * sim.BUILD_COSTS["house"]
	sim.build_at("farm", spots[0])
	sim.build_at("farm", spots[1])
	sim.build_at("house", spots[2])
	sim.build_at("house", spots[3])
	if sim.gold != 0:
		_fail("build costs wrong in long-run setup")
	for i in 100:
		sim.update()
	for p in spots:
		if not sim.buildings[p].complete:
			_fail("building never completed in long-run setup")
	var delivered_mid: int = sim.food_delivered
	var deposited_mid: int = sim.tax_deposited
	for i in 1450:
		sim.update()
	if sim.food_delivered <= delivered_mid:
		_fail("economy stalled: no deliveries in second half")
	if sim.tax_deposited <= deposited_mid:
		_fail("tax rounds stalled in second half")
	if sim.collector == null:
		_fail("collector missing in long run")
	if sim.pop < 1:
		_fail("total extinction in long run")
	if sim.gold < 0:
		_fail("negative resources in long run")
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
