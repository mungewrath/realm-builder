extends RefCounted

# Plain run state travels with the save, independently of the tuning file.
const PROTECTED_BUILDINGS := ["farm", "house"]
const DENSITY_PER_OMISSION := 0.10
const SETTING_OVERRIDES := {"raids_enabled": true, "wild_ecology": true}


static func begin(seed_value: int) -> Dictionary:
	return {"seed": seed_value, "bans": [], "enemies": [], "goal": {},
		"progress": 0, "won": false}


static func draw(pool: Array, rng: RandomNumberGenerator) -> String:
	return pool.pop_at(rng.randi_range(0, pool.size() - 1))


static func enemy_pool(den_kinds: Dictionary) -> Array:
	var enemies := []
	for kind in den_kinds:
		var row: Dictionary = den_kinds[kind]
		if row.hostile or row.get("role") in ["predator", "thief"]:
			enemies.append(kind)
	return enemies


static func choose_goal(sim, rng: RandomNumberGenerator) -> Dictionary:
	var options := ["gold", "build"]
	var buildings := []
	var can_recruit := false
	for kind in sim.build_costs:
		if not sim.building_banned(kind):
			buildings.append(kind)
			can_recruit = can_recruit or sim._is_hero_hall(kind)
	if sim.farm_carry > 0 and sim.farm_workers_per_farm > 0:
		options.append("food")
	if can_recruit and sim.heroes_enabled and sim.hero_arrival_chance > 0 and sim.hero_cap() > 0:
		options.append("heroes")
		if sim.hero_accuracy_max > 0 and sim.hero_base_accuracy > 0 \
				and sim.hero_base_damage > 0 and not sim.challenge.enemies.is_empty():
			options.append("purge")
	match draw(options, rng):
		"purge":
			var enemies: Array = sim.challenge.enemies.duplicate()
			var kind := draw(enemies, rng)
			var count := 0
			for den in sim.dens.values():
				if den.kind == kind:
					count += 1
			return {"type": "purge", "kind": kind, "target": count}
		"build":
			return {"type": "build", "kind": draw(buildings, rng), "target": rng.randi_range(2, 3)}
		"heroes":
			return {"type": "heroes", "target": ceili(rng.randi_range(2, 4) * 1.5)}
		"food":
			return {"type": "food", "target": rng.randi_range(8, 16) * 10}
		_:
			return {"type": "gold", "target": rng.randi_range(6, 12) * 75}
