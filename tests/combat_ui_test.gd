extends SceneTree

var failed := false

func _initialize() -> void:
	_test_health_text()
	_test_building_health()
	_test_den_health()
	_test_agent_sprites()
	_test_structure_attack_sprites()
	_test_marketplace_sprite_placement()
	_test_agent_movement_progress()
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

func _test_agent_sprites() -> void:
	var map = load("res://scripts/map_view.gd").new()
	var goblin: SpriteFrames = map._agent_frames("goblin", "")
	var warrior: SpriteFrames = map._agent_frames("hero", "warrior")
	if goblin == null or warrior == null or goblin == warrior:
		_fail("goblins and warriors should have distinct map animations")
		map.free()
		return
	if map._agent_frames("hero", "rogue") != null or map._agent_frames("guard", "") != null:
		_fail("rogues and guards should keep their existing map markers")
	var facings := {Vector2.DOWN: "s", Vector2(1, 1): "se", Vector2.RIGHT: "e",
		Vector2(1, -1): "ne", Vector2.UP: "n", Vector2(-1, -1): "nw",
		Vector2.LEFT: "w", Vector2(-1, 1): "sw"}
	for delta in facings:
		var direction: String = facings[delta]
		if map._movement_facing(delta, &"se") != StringName(direction):
			_fail("incorrect map facing for " + direction)
		for frames: SpriteFrames in [goblin, warrior]:
			for motion in ["idle", "walk", "attack"]:
				var clip := StringName(motion + "_" + direction)
				if not frames.has_animation(clip):
					_fail("missing clip " + String(clip))
	var agent = load("res://scripts/agents.gd").new()
	agent.kind = "hero"
	agent.hero_class = "warrior"
	if map._animated_agent_sprite(agent, Vector2.LEFT, 0.15, 0.15) \
			!= warrior.get_frame_texture(&"walk_w", 1):
		_fail("moving warrior should play the west walk cycle")
	if map._animated_agent_sprite(agent, Vector2.ZERO, 0.18, 0.18) \
			!= warrior.get_frame_texture(&"idle_w", 0):
		_fail("warrior should keep facing west after stopping")
	agent.swing_target = agent.pos + Vector2.UP
	if map._animated_agent_sprite(agent, Vector2.ZERO, 0.23, 0.23) \
			!= warrior.get_frame_texture(&"attack_n", 2):
		_fail("melee swing should face the target and reach its strike frame")
	if map._animated_agent_sprite(agent, Vector2.RIGHT, 0.23, 0.23) \
			!= warrior.get_frame_texture(&"walk_e", 2):
		_fail("starting to move should interrupt the attack and face the new direction")
	map.free()

func _test_structure_attack_sprites() -> void:
	var sim = _make_sim(306)
	var map = load("res://scripts/map_view.gd").new()
	var AgentC = load("res://scripts/agents.gd")
	var farm: Vector2i = sim.keep_pos + Vector2i(1, 1)
	sim.gold = 100
	if not sim.build_at("farm", farm):
		_fail("raid animation fixture could not place a farm")
		map.free()
		return
	sim.complete_building(farm)
	var goblin = AgentC.new()
	goblin.setup(sim, "goblin", farm + Vector2i.LEFT)
	goblin.target = farm
	goblin.purpose = AgentC.RAID
	goblin.state = AgentC.ACTING
	sim.agents = [goblin]
	sim._combat_step()
	var goblin_frames: SpriteFrames = map._agent_frames("goblin", "")
	if map._animated_agent_sprite(goblin, Vector2.ZERO, 0.19, 0.19) \
			!= goblin_frames.get_frame_texture(&"attack_e", 2):
		_fail("a goblin raiding a farm should swing toward it")
	var den: Vector2i = sim.dens.keys()[0]
	var warrior = AgentC.new()
	warrior.setup(sim, "hero", den + Vector2i.DOWN)
	warrior.hero_class = "warrior"
	warrior.hp = 10
	warrior.max_hp = 10
	sim.agents = [warrior]
	sim._combat_step()
	var warrior_frames: SpriteFrames = map._agent_frames("hero", "warrior")
	if map._animated_agent_sprite(warrior, Vector2.ZERO, 0.23, 0.23) \
			!= warrior_frames.get_frame_texture(&"attack_n", 2):
		_fail("a warrior besieging a lair should swing toward it")
	map.free()

func _test_marketplace_sprite_placement() -> void:
	var sim = _make_sim(304)
	var map = load("res://scripts/map_view.gd").new()
	var at := Vector2i(16, 18)
	sim.building_footprints = true
	var normal: Rect2 = map._marketplace_sprite_rect(sim.building_rect(at, "market"))
	sim.building_footprints = false
	var compact: Rect2 = map._marketplace_sprite_rect(sim.building_rect(at, "market"))
	if normal.size.x < 92.0 or normal.size.y < 60.0 or normal.size.x > 96.0 or normal.size.y > 64.0:
		_fail("marketplace art should fill its 3×2 tile plot without overhang")
	if compact.size.x > 32.0 or compact.size.y > 32.0 \
			or not is_equal_approx(normal.size.aspect(), compact.size.aspect()):
		_fail("marketplace art should fit the compact plot without stretching")
	if normal.get_center() != Vector2(560, 608) or compact.get_center() != Vector2(528, 592):
		_fail("marketplace art should be centered in both footprint modes")
	map.free()

func _test_agent_movement_progress() -> void:
	var map = load("res://scripts/map_view.gd").new()
	map.set_tick_length(2.0)
	# Sample quarter ticks: easing used to cover less ground near either end.
	for sample in range(5):
		if not is_equal_approx(map._movement_progress(sample * 0.5), sample * 0.25):
			_fail("agents should cover equal distances per quarter tick")
			break
	if map._movement_progress(-0.5) != 0.0 or map._movement_progress(2.5) != 1.0:
		_fail("agent movement should stay within the current tick's endpoints")
	map.free()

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
