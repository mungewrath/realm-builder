extends SceneTree

var failed := false

func _initialize() -> void:
	_test_health_text()
	_test_building_health()
	_test_den_health()
	_test_combat_feedback()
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
	sim.wild_ecology = false
	sim.attach_world(WorldC)
	sim.building_padding = false
	sim.building_footprints = false
	sim.unit_collision = false
	sim.set_fog_enabled(false)
	sim.keep_trickle = 0
	sim.raids_enabled = false
	sim.heroes_enabled = false
	return sim

func _test_health_text() -> void:
	var D = load("res://scripts/descriptions.gd")
	if D.health_text(7, 10) != "Health 7 / 10":
		_fail("health text wrong: " + D.health_text(7, 10))
	if D.health_text(3, 4, "Structure") != "Structure 3 / 4":
		_fail("health text label wrong")

func _test_building_health() -> void:
	var sim = _make_sim(301)
	var keep: Dictionary = sim.buildings[sim.keep_pos]
	if int(keep.get("hp", 0)) <= 0 or int(keep.get("hp", 0)) != int(keep.get("max_hp", 0)):
		_fail("keep has no full health")
	sim.gold = 100
	var farm: Vector2i = sim.keep_pos + Vector2i(1, 1)
	if not sim.build_at("farm", farm):
		_fail("farm build refused")
		return
	var b: Dictionary = sim.buildings[farm]
	if int(b.get("max_hp", 0)) != sim.building_max_hp("farm"):
		_fail("farm max hp not set from building table")
	if int(b.get("hp", 0)) != int(b.get("max_hp", -1)):
		_fail("new farm does not start at full health")
	sim.complete_building(farm)
	if int(sim.buildings[farm].get("hp", 0)) <= 0:
		_fail("completed farm lost its health")

func _test_den_health() -> void:
	var sim = _make_sim(303)
	if sim.dens.is_empty():
		_fail("no dens to check")
		return
	for p in sim.dens:
		var den: Dictionary = sim.dens[p]
		if int(den.get("max_hp", 0)) != int(sim.den_hp):
			_fail("den at %s has no max hp" % p)
		if int(den.get("hp", 0)) <= 0:
			_fail("den at %s has no health" % p)

func _test_combat_feedback() -> void:
	var sim = _make_sim(305)
	var AgentC = load("res://scripts/agents.gd")
	var tile: Vector2i = sim.keep_pos + Vector2i(4, 4)
	var hero = AgentC.new()
	hero.setup(sim, "hero", tile)
	hero.hero_class = "warrior"
	hero.home = sim.keep_pos
	hero.level = 1
	hero.hp = 999
	hero.max_hp = 999
	hero.pos = Vector2(tile) + Vector2(0.5, 0.5)
	hero.state = "idle"
	hero.path = []
	var gob = AgentC.new()
	gob.setup(sim, "goblin", tile)
	gob.home = sim.dens.keys()[0]
	gob.hp = 999
	gob.max_hp = 999
	gob.pos = Vector2(tile) + Vector2(1.5, 0.5)
	gob.state = "idle"
	gob.purpose = ""
	gob.path = []
	sim.agents.append(hero)
	sim.agents.append(gob)
	var seen := {}
	for i in 300:
		sim.update()
		for e in sim.combat_feedback:
			if e.kind == "hit" and int(e.amount) <= 0:
				_fail("hit feedback without damage")
			if e.kind == "miss" and int(e.amount) != 0:
				_fail("miss feedback with damage")
			seen["%s_%s" % [e.side, e.kind]] = true
		if seen.size() >= 4:
			break
	for key in ["realm_hit", "realm_miss", "foe_hit", "foe_miss"]:
		if not seen.has(key):
			_fail("combat feedback never produced " + key)
