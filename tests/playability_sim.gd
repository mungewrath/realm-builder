extends SceneTree
## Manual campaign probe, not a pass/fail regression test.
## godot --headless --script tests/playability_sim.gd -- active 20261114 shipped

const WorldC = preload("res://scripts/world.gd")
const KingdomC = preload("res://scripts/kingdom.gd")
const SettingsC = preload("res://scripts/game_settings.gd")
const SNAPSHOTS := [180, 300, 600, 900]
const OPENINGS := {
	"passive": [],
	"defend": ["guardhouse", "farm", "guardhouse", "market"],
	"active": ["guardhouse", "ranger_hut", "farm", "training_hall", "market"],
}

var sim := KingdomC.new()
var world := WorldC.new()
var opening: Array
var next_build := 0
var first_raid := 0
var first_loss := 0
var first_hero := 0
var peak_raiders := 0
var keep_min_hp := 0
var den_flag_clicks := 0
var explore_flag_clicks := 0
var first_clear := 0
var all_charted := 0
var first_both := 0
var initial_dens := 0
var next_scout_point := 0
var seen_agents := {}
var chartable := PackedByteArray()
var chartable_total := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var policy := args[0] if args.size() > 0 else "active"
	var world_seed := int(args[1]) if args.size() > 1 else 20261114
	var profile := args[2] if args.size() > 2 else "shipped"
	if not OPENINGS.has(policy) or profile not in ["shipped", "compact", "campaign", "short"]:
		printerr("Usage: playability_sim.gd -- [passive|defend|active] [seed] [shipped|compact|campaign|short]")
		quit(1)
		return
	opening = OPENINGS[policy]
	# Ignore personal settings and autosaves; keep the shipped config layer.
	var settings := SettingsC.new("", SettingsC.SHIPPED_PATH, false)
	if profile != "shipped":
		var scale := 1 if profile == "short" else 2
		settings.set_values({"map_scale": scale, "forest_blobs": 9 * scale * scale,
			"swamp_blobs": 9 * scale * scale, "mountain_blobs": 8 * scale})
	if profile in ["campaign", "short"]:
		settings.set_values({"den_spawn_chance": 0.0, "hero_cap_min": 2,
			"hero_reveal": 6.0})
	settings.apply_to(sim, world, false)
	world.generate(world_seed)
	sim.attach_world(world)
	_measure_chartable()
	initial_dens = sim._count_goblin_dens()
	keep_min_hp = sim.buildings[sim.keep_pos].hp
	print("RUN ", {"policy": policy, "seed": world_seed, "profile": profile,
		"map": [world.size_x, world.size_y], "initial_goblin_dens": initial_dens})
	_snapshot()
	for i in range(1, SNAPSHOTS[-1] + 1):
		if i % 10 == 1:
			_act(policy)
		sim.update()
		if first_raid == 0 and sim.raids_launched > 0:
			first_raid = i
		if first_loss == 0 and sim.buildings_razed > 0:
			first_loss = i
		if first_hero == 0 and sim.heroes_spawned > 0:
			first_hero = i
		var raiders := 0
		var goblins := 0
		for a in sim.agents:
			seen_agents[a] = true
			if a.kind == "goblin":
				goblins += 1
				if a.purpose == KingdomC.AgentC.RAID:
					raiders += 1
		peak_raiders = maxi(peak_raiders, raiders)
		keep_min_hp = mini(keep_min_hp, int(sim.buildings.get(sim.keep_pos, {}).get("hp", 0)))
		if first_clear == 0 and goblins == 0 and sim._count_goblin_dens() == 0:
			first_clear = i
		if all_charted == 0 and sim.tiles_explored == world.tiles.size():
			all_charted = i
		if first_both == 0 and all_charted > 0 and first_clear > 0 \
				and goblins == 0 and sim._count_goblin_dens() == 0:
			first_both = i
		if i in SNAPSHOTS:
			_snapshot()
	print("TIMING ", {"first_raid": first_raid, "first_loss": first_loss, "first_hero": first_hero,
		"first_goblin_free": first_clear, "all_tiles_charted": all_charted, "first_both": first_both,
		"peak_active_raiders": peak_raiders, "keep_min_hp": keep_min_hp})
	# Agents and their targets can hold RefCounted cycles after the last step.
	for a in seen_agents:
		a.target_agent = null
		a.last_attacker = null
		a.kingdom = null
	seen_agents.clear()
	sim.agents.clear()
	sim.collector = null
	quit()

func _measure_chartable() -> void:
	# Terrain-only estimate: flood the keep's component and add everything
	# within hero sight of it, plus the starting keep reveal. Ignore units and
	# building footprints; temporary obstructions aren't map geometry.
	chartable = sim.explored.duplicate()
	var reachable := {sim.keep_pos: true}
	var queue: Array[Vector2i] = [sim.keep_pos]
	var offsets: Array[Vector2i] = []
	var radius := ceili(sim.hero_reveal)
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if Vector2(x, y).length() <= sim.hero_reveal:
				offsets.append(Vector2i(x, y))
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		for d in offsets:
			var q := p + d
			if world.in_bounds(q):
				chartable[q.y * world.size_x + q.x] = 1
		# Four neighbors suffice: a legal diagonal already has a cardinal route.
		for i in 4:
			var q: Vector2i = p + WorldC.DIRS_ALL[i]
			if not reachable.has(q) and world.is_walkable(q):
				reachable[q] = true
				queue.append(q)
	chartable_total = chartable.count(1)

func _act(policy: String) -> void:
	if policy == "passive":
		return
	if next_build < opening.size() and _build(opening[next_build]):
		next_build += 1
	# Rebuild the basic economy after losses; avoid duplicating pending sites.
	if sim.tick >= 30 and _building_count("farm") == 0:
		_build("farm")
	if sim.tick >= 30 and _building_count("house") == 0:
		_build("house")
	if policy != "active" or sim.heroes_spawned == 0 or sim.tick % 30 != 0:
		return
	var known: Array[Vector2i] = []
	for p in sim.dens:
		if sim.explored_at(p) and sim.dens[p].kind == "goblin_den" and not sim.bounties.has(p):
			known.append(p)
	known.sort_custom(func(a, b): return a.distance_squared_to(sim.keep_pos) < b.distance_squared_to(sim.keep_pos))
	if not known.is_empty() and sim.gold >= 60 + sim.bounty_fee * 2:
		for i in 2:
			if sim.post_bounty(known[0]):
				den_flag_clicks += 1
	if sim.tick % 60 != 0 or sim.gold < 60 + sim.bounty_fee * 2 or sim.explore_bounties.size() >= 2:
		return
	# Aim flags around the compass, first nearby and then farther out.
	# The player-facing placement rule rejects blocked or already charted spots.
	for i in 24:
		var point := next_scout_point % 24
		next_scout_point += 1
		var direction: Vector2i = WorldC.DIRS_ALL[point % 8]
		var reach := Vector2(world.size_x, world.size_y) * (0.16 + 0.14 * float(point / 8))
		var p := sim.keep_pos + Vector2i(Vector2(direction) * reach)
		if not sim.explore_bounties.has(p) and sim.can_post_explore_bounty(p):
			for click in 2:
				if sim.post_explore_bounty(p):
					explore_flag_clicks += 1
			break

func _building_count(kind: String) -> int:
	var count := 0
	for b in sim.buildings.values():
		if b.kind == kind:
			count += 1
	return count

func _build(kind: String) -> bool:
	if sim.gold < sim.build_costs[kind]:
		return false
	var center := sim.keep_pos
	if kind == "guardhouse" and _building_count(kind) == 0:
		for p in sim.buildings:
			if sim.buildings[p].kind == "farm":
				center = p
				break
	var best := Vector2i(-1, -1)
	var best_distance := INF
	for y in range(center.y - 14, center.y + 15):
		for x in range(center.x - 14, center.x + 15):
			var p := Vector2i(x, y)
			var distance := p.distance_squared_to(center)
			if distance < best_distance and sim.explored_at(p) and sim.can_build_at(p, kind):
				best = p
				best_distance = distance
	return best.x >= 0 and sim.build_at(kind, best)

func _snapshot() -> void:
	var goblin_dens := sim._count_goblin_dens()
	var chartable_seen := 0
	for i in chartable.size():
		chartable_seen += chartable[i] & sim.explored[i]
	var known := 0
	for p in sim.dens:
		if sim.explored_at(p) and sim.dens[p].kind == "goblin_den":
			known += 1
	var heroes := {}
	var goblins := 0
	for a in sim.agents:
		if a.kind == "hero" and a.kingdom_owned:
			heroes[a.hero_class] = heroes.get(a.hero_class, 0) + 1
		elif a.kind == "goblin":
			goblins += 1
	var buildings := {}
	for b in sim.buildings.values():
		var label: String = b.kind if b.complete else b.kind + "_site"
		buildings[label] = buildings.get(label, 0) + 1
	print("SNAP ", {"tick": sim.tick, "raids": sim.raids_launched, "razed": sim.buildings_razed,
		"map_pct": snappedf(100.0 * sim.tiles_explored / world.tiles.size(), 0.1),
		"chartable_pct": snappedf(100.0 * chartable_seen / maxi(1, chartable_total), 0.1),
		"chartable_left": chartable_total - chartable_seen,
		"open_pct": snappedf(100.0 * sim.open_tiles_explored / maxi(1, sim.open_tile_total), 0.1),
		"goblin_dens": goblin_dens, "known_goblin_dens": known, "goblins": goblins,
		"new_dens": sim.dens_spawned, "goblin_dens_removed": initial_dens + sim.dens_spawned - goblin_dens,
		"heroes": heroes, "hero_deaths": sim.heroes_fallen, "guard_deaths": sim.guards_fallen,
		"buildings": buildings, "gold": sim.gold, "pop": sim.pop,
		"den_flag_clicks": den_flag_clicks, "den_reward_paid": sim.bounties_paid,
		"explore_flag_clicks": explore_flag_clicks, "explore_flags_paid": sim.explore_bounties_paid})
