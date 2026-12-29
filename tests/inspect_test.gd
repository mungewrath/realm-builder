extends SceneTree

# M2.5 inspector content tests: blurbs exist for every building, status
# wording is tiered (vague, not formulaic), agent activity covers all states.

var failed := false

func _initialize() -> void:
	_test_building_text()
	_test_den_text()
	_test_wild_den_text()
	_test_creature_titles()
	_test_purse_tiers()
	_test_explore_bounty_text()
	_test_site_status()
	_test_farm_status()
	_test_agent_lines()
	print("RESULT: %s" % ["PASS" if not failed else "FAIL"])
	quit(1 if failed else 0)

func _fail(msg: String) -> void:
	failed = true
	print("FAIL: " + msg)

func _make_sim(seed_value: int):
	var WorldC = load("res://scripts/world.gd").new()
	WorldC.generate(seed_value)
	var sim = load("res://scripts/kingdom.gd").new()
	sim.wild_ecology = false # inspector content; ecology has its own suite
	sim.attach_world(WorldC)
	sim.building_padding = false
	sim.building_footprints = false # existing fixtures stay 1x1; footprint checks live in sim_test
	sim.unit_collision = false
	sim.set_fog_enabled(false) # inspector content without fog gates
	sim.keep_trickle = 0 # exact gold accounting; trickle has its own check
	return sim

func _test_building_text() -> void:
	var D = load("res://scripts/descriptions.gd")
	for kind in ["castle", "farm", "house", "guardhouse", "training_hall"]:
		if D.building_title(kind) == "":
			_fail("missing title for " + kind)
		if D.building_blurb(kind) == "":
			_fail("missing blurb for " + kind)
	if D.building_blurb("nope") != "":
		_fail("unknown building should have empty blurb")

func _test_den_text() -> void:
	var D = load("res://scripts/descriptions.gd")
	if D.den_title() == "" or D.den_blurb() == "":
		_fail("den title/blurb missing")
	var tiers := {}
	for level in [1, 2, 3]:
		var s: String = D.den_status({"level": level})
		if s == "":
			_fail("empty den status at level %d" % level)
		if tiers.has(s):
			_fail("den status tiers not distinct at level %d" % level)
		tiers[s] = level
	var moods := {}
	for mood in ["muster", "prowl", "forage", "rest"]:
		var s: String = D.den_status({"level": 1, "intent": mood})
		if s == "":
			_fail("empty den status for mood %s" % mood)
		moods[s] = mood
	if moods.size() != 4:
		_fail("den mood statuses not distinct")

func _test_wild_den_text() -> void:
	# Every den kind gets its own title, blurb, and status.
	var D = load("res://scripts/descriptions.gd")
	var titles := {}
	var kinds := ["goblin_den", "rabbit_warren", "wolf_den", "spider_den",
		"frog_den", "owlbear_den", "kobold_den", "gnome_enclave", "bandit_camp",
		"hag_coven"]
	for kind in kinds:
		var t: String = D.den_title(kind)
		if t == "" or D.den_blurb(kind) == "":
			_fail("missing den text for %s" % kind)
		titles[t] = kind
	if titles.size() != kinds.size():
		_fail("den titles not distinct: %s" % titles.keys())
	for kind in kinds:
		var s: String = D.den_status({"kind": kind, "food": 3, "gold": 2})
		if s == "":
			_fail("empty den status for %s" % kind)
	var tiers := {}
	for food in [0, 2, 6]:
		var s: String = D.den_status({"kind": "rabbit_warren", "food": food})
		if s == "":
			_fail("empty wild den status at food %d" % food)
		tiers[s] = food
	if tiers.size() != 3:
		_fail("wild den status tiers not distinct")

func _test_creature_titles() -> void:
	# Wild creatures are named by species, never "Stranger".
	var D = load("res://scripts/descriptions.gd")
	var sim = _make_sim(9)
	var AgentC = load("res://scripts/agents.gd")
	for species in ["rabbit", "wolf", "spider", "frog", "owlbear"]:
		var a = AgentC.new()
		a.species = species
		a.setup(sim, "creature", sim.keep_pos)
		var t: String = D.unit_title(a)
		if t == "Stranger" or t == "":
			_fail("creature %s shows as %s" % [species, t])
		if D.agent_activity(a) == "":
			_fail("creature %s has no idle activity line" % species)

func _test_purse_tiers() -> void:
	var D = load("res://scripts/descriptions.gd")
	var sim = _make_sim(3)
	var p := Vector2i(0, 0)
	var tiers := {}
	for tax in [0, 3, 8, 13]:
		var b := {"kind": "house", "complete": true, "tax": tax}
		var s: String = D.building_status("house", p, b, sim)
		if s == "":
			_fail("empty purse status at tax=%d" % tax)
		if tiers.has(s):
			_fail("purse tiers not distinct at tax=%d" % tax)
		tiers[s] = tax
	if D.building_status("house", p, {"kind": "house", "complete": true, "tax": 0}, sim) \
			.findn("empty") == -1:
		_fail("empty purse should read as empty")

func _test_explore_bounty_text() -> void:
	var D = load("res://scripts/descriptions.gd")
	if D.explore_bounty_title() == "" or D.explore_bounty_blurb() == "":
		_fail("explore bounty card text missing")
	var sim = _make_sim(61)
	var unposted: String = D.explore_bounty_status(0, sim)
	if not unposted.contains(str(sim.BOUNTY_FEE)):
		_fail("unposted explore status omits the fee: %s" % unposted)
	var posted: String = D.explore_bounty_status(18, sim)
	if not posted.contains("18"):
		_fail("posted explore status omits the reward: %s" % posted)

func _test_site_status() -> void:
	var D = load("res://scripts/descriptions.gd")
	var sim = _make_sim(5)
	var early: String = D.building_status("farm", Vector2i.ZERO,
		{"kind": "farm", "complete": false, "progress": 0}, sim)
	var late: String = D.building_status("farm", Vector2i.ZERO,
		{"kind": "farm", "complete": false, "progress": sim.BUILD_WORK_TICKS - 1}, sim)
	if early == "" or late == "":
		_fail("empty construction status")
	if early == late:
		_fail("construction progress tiers not distinct")

func _test_farm_status() -> void:
	var D = load("res://scripts/descriptions.gd")
	var sim = _make_sim(7)
	var farm: Vector2i = sim.keep_pos + Vector2i(1, 1)
	sim.build_at("farm", farm)
	sim.buildings[farm].complete = true
	var empty: String = D.building_status("farm", farm, sim.buildings[farm], sim)
	if empty.findn("awaiting hands") == -1:
		_fail("unworked farm should await hands: " + empty)
	var a = load("res://scripts/agents.gd").new()
	a.setup(sim, "peasant", farm)
	sim.agents.append(a)
	a.assign(farm, "farm")
	a.pos = Vector2(farm) + Vector2(0.5, 0.5)
	a.state = "acting"
	var worked: String = D.building_status("farm", farm, sim.buildings[farm], sim)
	if worked == empty:
		_fail("worked farm status should differ")
	if worked.findn("hands") == -1:
		_fail("worked farm should mention hands: " + worked)

func _test_agent_lines() -> void:
	var D = load("res://scripts/descriptions.gd")
	var sim = _make_sim(11)
	var seen := {}
	var cases := [
		["idle", "farm", 0],
		["to_target", "farm", 0],
		["acting", "farm", 0],
		["to_target", "build", 0],
		["acting", "build", 0],
		["returning", "farm", 8],
		["fleeing", "farm", 0],
	]
	var a = load("res://scripts/agents.gd").new()
	a.setup(sim, "peasant", sim.keep_pos)
	sim.agents.append(a)
	for c in cases:
		a.state = c[0]
		a.purpose = c[1]
		a.carrying = c[2]
		var s: String = D.agent_line(a)
		if s == "":
			_fail("empty agent line for %s/%s" % [c[0], c[1]])
		if seen.has(s):
			_fail("duplicate agent line for %s/%s" % [c[0], c[1]])
		seen[s] = true
	a.state = "idle"
	a.purpose = ""
	a.carrying = 0
	var peasant_line: String = D.agent_line(a)
	if peasant_line.findn("Peasant") == -1:
		_fail("peasant role missing from line: " + peasant_line)
	a.kind = "collector"
	a.pouch = 5
	var collector_line: String = D.agent_line(a)
	if collector_line.findn("Tax Collector") == -1:
		_fail("collector role missing from line: " + collector_line)
	if collector_line == peasant_line.replace("Peasant", "Tax Collector") \
			and collector_line.findn("waiting") == -1:
		_fail("collector idle line should differ from peasant idle")
	# M3: guards and goblins get their own activities.
	a.kind = "guard"
	a.carrying = 0
	a.pouch = 0
	var guard_cases := [
		["idle", ""],
		["to_target", "intercept"],
		["to_target", "assault"],
		["to_target", "patrol"],
		["acting", "assault"],
		["acting", "patrol"],
		["fleeing", ""],
	]
	var guard_seen := {}
	for c in guard_cases:
		a.state = c[0]
		a.purpose = c[1]
		var s: String = D.agent_line(a)
		if s == "":
			_fail("empty guard line for %s/%s" % [c[0], c[1]])
		if guard_seen.has(s):
			_fail("duplicate guard line for %s/%s" % [c[0], c[1]])
		guard_seen[s] = true
	if guard_seen.keys()[0].findn("Guard") == -1:
		_fail("guard role missing from line: " + guard_seen.keys()[0])
	a.kind = "goblin"
	var goblin_cases := [
		["to_target", "raid", 0],
		["acting", "raid", 0],
		["returning", "raid", 6],
		["fleeing", "raid", 0],
		["to_target", "wander", 0],
		["to_target", "prowl", 0],
		["to_target", "forage", 0],
		["acting", "forage", 0],
		["returning", "forage", 5],
	]
	var goblin_seen := {}
	for c in goblin_cases:
		a.state = c[0]
		a.purpose = c[1]
		a.carrying = c[2]
		a.loot_kind = "food" if c[1] == "forage" else ""
		var s: String = D.agent_line(a)
		if s == "":
			_fail("empty goblin line for %s" % c[0])
		if goblin_seen.has(s):
			_fail("duplicate goblin line for %s" % c[0])
		goblin_seen[s] = true
	if goblin_seen.keys()[0].findn("Goblin") == -1:
		_fail("goblin role missing from line: " + goblin_seen.keys()[0])
	# Idle lines reflect the goblin's personal behavior, not the den — and
	# "at the den" only when actually near it.
	a.state = "idle"
	a.purpose = ""
	a.carrying = 0
	a.pos = Vector2(a.home) + Vector2(6.5, 0.5) # far from home
	var idle_cases := {"lurk": "", "wander": "", "prowl": ""}
	var idle_seen := {}
	for b in idle_cases:
		a.behavior = b
		var s: String = D.agent_line(a)
		if s == "":
			_fail("empty goblin idle line for behavior %s" % b)
		if idle_seen.has(s):
			_fail("duplicate goblin idle line for behavior %s" % b)
		idle_seen[s] = true
	if idle_seen.keys()[0].findn("den") != -1:
		_fail("away goblin lurk line should not say 'at the den'")
	a.pos = Vector2(a.home) + Vector2(0.5, 0.5) # at the den
	if D.agent_line(a).findn("loitering at the den") == -1:
		_fail("goblin at den should say 'loitering at the den'")
	a.fighting = true
	if D.agent_line(a).findn("defend") == -1:
		_fail("fighting goblin line missing")
	a.fighting = false
	# Guard idle lines: at the post vs away on the round.
	a.kind = "guard"
	a.behavior = "patrol"
	if D.agent_line(a).findn("waiting at the guardhouse") == -1:
		_fail("guard at post line missing")
	a.pos = Vector2(a.home) + Vector2(5.5, 0.5)
	if D.agent_line(a).findn("pausing on the watch round") == -1:
		_fail("guard away patrol-pause line missing")
	a.behavior = "lurk"
	if D.agent_line(a).findn("standing easy") == -1:
		_fail("guard away standing-easy line missing")
	# Assault lines name the actual lair, not always "goblin den".
	a.kind = "hero"
	a.state = "acting"
	a.purpose = "assault"
	var kp: Vector2i = sim.keep_pos + Vector2i(2, 2)
	sim.dens[kp] = {"kind": "kobold_den", "level": 1, "hp": 1, "food": 1,
		"gold": 0, "unmet": 0, "regrow": 0}
	a.quest_den = kp
	var hero_line: String = D.agent_line(a)
	if hero_line.findn("kobold burrow") == -1:
		_fail("hero assault line should name the lair: " + hero_line)
	if hero_line.findn("goblin") != -1:
		_fail("hero assault line still says goblin den: " + hero_line)
	sim.dens.erase(kp)
	a.quest_den = Vector2i.ZERO
