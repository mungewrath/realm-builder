extends RefCounted

# Central registry for every tunable game value ("most constants").
#
# Code defaults live in kingdom.gd / world.gd / agents.gd as before (the
# uppercase consts and the instance vars seeded from them). This script is
# the schema the settings screen is built from plus the layered loader:
#
#   code defaults  <  shipped file  <  user file / browser storage
#   (schema below)    res://settings/   user://game_settings.cfg, and on
#                       game_settings.cfg  the web localStorage (synchronous,
#                                          so a refresh keeps the values;
#                                          user:// on web is IndexedDB and
#                                          flushes asynchronously)
#
# "Export" writes the effective values out as a cfg file that can be dropped
# into settings/game_settings.cfg in source control; the next build then
# ships those values as its defaults. See MANUAL.md ("Tuning the Realm").

const KingdomC = preload("res://scripts/kingdom.gd")
const WorldC = preload("res://scripts/world.gd")

const SHIPPED_PATH := "res://settings/game_settings.cfg"
const USER_PATH := "user://game_settings.cfg"
const LS_KEY := "majesty.game_settings.v1"
const IMPORT_TMP_PATH := "user://_game_settings_import.cfg"

const SECTION_TITLES := {
	"start": "Game Start & World",
	"economy": "Economy, Buildings & Costs",
	"halls": "Halls & Production",
	"heroes": "Heroes",
	"combat": "Combat & Units",
	"weather": "Wildlife, Dens & Ecology",
	"factions": "Factions, Plague & the Unquiet",
	"vision": "Vision & Fog",
}

var user_path: String = USER_PATH
var shipped_path: String = SHIPPED_PATH
var use_local_storage: bool = true

var schema: Array = []
var sections: Array = []
var code_defaults: Dictionary = {}
var shipped_values: Dictionary = {}
var user_values: Dictionary = {}
var values: Dictionary = {}
var _by_key: Dictionary = {}
var _prop_cache: Dictionary = {}


func _init(p_user_path: String = USER_PATH, p_shipped_path: String = SHIPPED_PATH,
		p_use_local_storage: bool = true) -> void:
	user_path = p_user_path
	shipped_path = p_shipped_path
	use_local_storage = p_use_local_storage
	_build_schema()
	_load_layers()


func entry(key: String) -> Dictionary:
	return _by_key.get(key, {})


func get_value(key: String, fallback = null):
	return values.get(key, fallback)


func is_explicit(key: String) -> bool:
	return shipped_values.has(key) or user_values.has(key)


func is_user_modified(key: String) -> bool:
	return user_values.has(key)


func section_keys(section: String) -> Array:
	var out := []
	for e in schema:
		if e.section == section:
			out.append(e.key)
	return out


func _has_property(obj: Object, prop: String) -> bool:
	var cache_key := str(obj.get_instance_id()) + ":" + prop
	if _prop_cache.has(cache_key):
		return _prop_cache[cache_key]
	var found := false
	for p in obj.get_property_list():
		if String(p.name) == prop:
			found = true
			break
	_prop_cache[cache_key] = found
	return found


func _title(s: String) -> String:
	return s.replace("_", " ").capitalize()


# --- Schema -------------------------------------------------------------------
# Defaults are read from the live code (script consts and fresh instances), so
# the schema cannot silently drift from the simulation; settings_test pins it.

func _add(section: String, key: String, label: String, kind: String, default,
		lo: float, hi: float, step: float, scope: String = "live",
		hint: String = "") -> void:
	var e := {
		"key": key, "section": section, "label": label, "kind": kind,
		"default": default, "min": lo, "max": hi, "step": step,
		"scope": scope, "hint": hint,
	}
	schema.append(e)
	_by_key[key] = e
	code_defaults[key] = default
	if not sections.has(section):
		sections.append(section)


func _i(section: String, key: String, label: String, default: int, lo: int, hi: int,
		scope: String = "live", hint: String = "") -> void:
	_add(section, key, label, "int", default, float(lo), float(hi), 1.0, scope, hint)


func _f(section: String, key: String, label: String, default: float, lo: float,
		hi: float, step: float, scope: String = "live", hint: String = "") -> void:
	_add(section, key, label, "float", default, lo, hi, step, scope, hint)


func _b(section: String, key: String, label: String, default: bool,
		scope: String = "live", hint: String = "") -> void:
	_add(section, key, label, "bool", default, 0.0, 1.0, 1.0, scope, hint)


func _build_schema() -> void:
	var K = KingdomC
	var P = KingdomC.new()
	var W = WorldC.new()

	# Game start & world (mostly pre-game: applied before the world exists).
	_i("start", "start_gold", "Starting gold", K.START_GOLD, 0, 100000, "restart",
		"Applies when a realm starts.")
	_i("start", "start_pop", "Starting population", K.START_POP, 1, 500, "restart")
	_i("start", "world_seed", "World seed", 20261114, 0, 2147483647, "restart",
		"Same seed, same wilderness.")
	_i("start", "map_scale", "Map scale", int(W.map_scale), 1, 6, "restart",
		"Multiplies the base map size. Bigger worlds are slower to explore.")
	_i("start", "base_size_x", "Base map width", int(W.base_size_x), 12, 96, "restart")
	_i("start", "base_size_y", "Base map height", int(W.base_size_y), 12, 96, "restart")
	_i("start", "forest_blobs", "Forest regions", int(W.forest_blobs), 0, 400, "restart",
		"Only overrides the count derived from map scale when changed.")
	_i("start", "forest_blob_size", "Forest region size", int(W.forest_blob_size), 1, 400, "restart")
	_i("start", "swamp_blobs", "Marsh regions", int(W.swamp_blobs), 0, 400, "restart")
	_i("start", "swamp_blob_size", "Marsh region size", int(W.swamp_blob_size), 1, 400, "restart")
	_i("start", "mountain_blobs", "Mountain outcrops", int(W.mountain_blobs), 0, 200, "restart")
	_i("start", "mountain_blob_size", "Mountain outcrop size", int(W.mountain_blob_size), 1, 200, "restart")
	_f("start", "mountain_blob_radius", "Mountain outcrop radius", float(W.mountain_blob_radius),
		0.5, 20.0, 0.5, "restart")
	_b("start", "seed_starting_buildings", "Seed starting buildings", bool(P.seed_starting_buildings), "restart")
	_b("start", "building_padding", "Building breathing room", bool(P.building_padding), "restart",
		"Buildings keep clear ground between them.")
	_b("start", "building_footprints", "Building footprints", bool(P.building_footprints), "restart")
	_b("start", "unit_collision", "Units cannot share a tile", bool(P.unit_collision), "restart")
	_b("start", "fog_enabled", "Fog of war", bool(P.fog_enabled))
	_b("start", "wild_ecology", "Wild ecology (dens & creatures)", bool(P.wild_ecology), "restart",
		"Roll the Bones always runs the ecology system with its own lair roster.")
	_b("start", "raids_enabled", "Goblin raids", bool(P.raids_enabled), "live",
		"In Roll the Bones, goblin raids depend on whether goblin dens were rolled.")
	_b("start", "heroes_enabled", "Heroes arrive", bool(P.heroes_enabled))
	_i("start", "peasant_agent_cap", "Visible peasant workers", K.PEASANT_AGENT_CAP, 1, 40)
	_i("start", "event_log_max", "Event log size", K.EVENT_LOG_MAX, 10, 2000)

	# Economy & buildings.
	for kind in K.BUILD_COSTS:
		_i("economy", "build_cost." + kind, _title(kind) + " cost",
			int(K.BUILD_COSTS[kind]), 0, 10000)
	for kind in K.BUILDING_HEALTH:
		_i("economy", "building_health." + kind, _title(kind) + " health",
			int(K.BUILDING_HEALTH[kind]), 1, 5000, "live",
			"Applies to new buildings.")
	for kind in K.BUILDING_SIZES:
		var sz: Vector2i = K.BUILDING_SIZES[kind]
		_i("economy", "building_size." + kind + ".x", _title(kind) + " width",
			sz.x, 1, 10, "restart")
		_i("economy", "building_size." + kind + ".y", _title(kind) + " height",
			sz.y, 1, 10, "restart")
	for kind in K.BUILD_TAX:
		_i("economy", "build_tax." + kind + ".rate", _title(kind) + " tax rate",
			int(K.BUILD_TAX[kind].rate), 0, 100)
		_i("economy", "build_tax." + kind + ".cap", _title(kind) + " tax purse cap",
			int(K.BUILD_TAX[kind].cap), 0, 1000)
	_i("economy", "farm_work_ticks", "Farm work ticks", K.FARM_WORK_TICKS, 1, 60)
	_i("economy", "farm_carry", "Farm carry (food per trip)", K.FARM_CARRY, 0, 200)
	_i("economy", "farm_workers_per_farm", "Farmers per farm", K.FARM_WORKERS_PER_FARM, 0, 12)
	_i("economy", "farm_capacity_pop", "Population fed per farm", K.FARM_CAPACITY_POP, 0, 100)
	_i("economy", "house_capacity_pop", "Population housed per house", K.HOUSE_CAPACITY_POP, 0, 100)
	_i("economy", "growth_food", "Food for a new soul", K.GROWTH_FOOD, 1, 500)
	_i("economy", "build_work_ticks", "Construction work ticks", K.BUILD_WORK_TICKS, 1, 120)
	_i("economy", "repair_amount", "Repair per work beat", K.REPAIR_AMOUNT, 0, 100)
	_i("economy", "tax_rate_ticks", "Tax accrual every N ticks", K.TAX_RATE_TICKS, 1, 120)
	_i("economy", "shortage_grace", "Shortage grace ticks", int(P.shortage_grace), 0, 1000)
	_i("economy", "keep_trickle", "Palace trickle (gold)", int(P.keep_trickle), 0, 500)
	_i("economy", "keep_trickle_ticks", "Palace trickle every N ticks", int(P.keep_trickle_ticks), 1, 600)
	_i("economy", "drain_cost", "Drain marsh cost", int(P.drain_cost), 0, 5000)
	_i("economy", "clear_cost", "Clear woods cost", int(P.clear_cost), 0, 5000)
	_i("economy", "terrain_work_ticks", "Terrain work ticks", K.TERRAIN_WORK_TICKS, 1, 120)
	_i("economy", "tribute_cost", "Tribute cost", int(P.tribute_cost), 0, 5000)
	_i("economy", "tribute_ticks", "Tribute lasts (ticks)", int(P.tribute_ticks), 1, 5000)
	_i("economy", "bounty_fee", "Bounty posting fee", K.BOUNTY_FEE, 0, 5000)
	_i("economy", "bounty_overhead", "Bounty office cut", K.BOUNTY_OVERHEAD, 0, 1000)
	_i("economy", "gear_cost", "Gear price", K.GEAR_COST, 0, 5000)

	# Halls & production.
	_i("halls", "gear_forge_ticks", "Forge a gear point every N ticks", K.GEAR_FORGE_TICKS, 1, 600)
	_i("halls", "gear_stock_cap", "Gear stock cap", K.GEAR_STOCK_CAP, 0, 100)
	_i("halls", "mana_trickle_ticks", "Mana every N ticks", K.MANA_TRICKLE_TICKS, 1, 600)
	_i("halls", "mana_stock_cap", "Mana stock cap", K.MANA_STOCK_CAP, 0, 100)
	_i("halls", "tower_scry_ticks", "Tower scry every N ticks", K.TOWER_SCRY_TICKS, 1, 600)
	_f("halls", "tower_reveal", "Tower scry sight", K.TOWER_REVEAL, 0.0, 30.0, 0.5)
	_i("halls", "ranger_watch_ticks", "Ranger watch every N ticks", K.RANGER_WATCH_TICKS, 1, 600)
	_f("halls", "ranger_reveal", "Ranger hut sight", K.RANGER_REVEAL, 0.0, 30.0, 0.5)
	_i("halls", "ranger_calm_radius", "Ranger calm radius", int(P.ranger_calm_radius), 0, 60)
	_i("halls", "mead_brew_ticks", "Mead brew every N ticks", K.MEAD_BREW_TICKS, 1, 600)
	_i("halls", "mead_stock_cap", "Mead stock cap", K.MEAD_STOCK_CAP, 0, 100)
	_i("halls", "herb_grow_ticks", "Herbs grow every N ticks", K.HERB_GROW_TICKS, 1, 600)
	_i("halls", "herb_stock_cap", "Herb stock cap", K.HERB_STOCK_CAP, 0, 100)
	_i("halls", "herb_cure_ticks", "Grove curse-lift every N ticks", K.HERB_CURE_TICKS, 1, 600)
	_i("halls", "shrine_ward_radius", "Shrine ward radius", int(P.shrine_ward_radius), 0, 60)

	# Heroes.
	_i("heroes", "hero_attraction_ticks", "Attraction roll every N ticks", int(P.hero_attraction_ticks), 1, 600)
	_f("heroes", "hero_arrival_chance", "Arrival chance per roll", float(P.hero_arrival_chance), 0.0, 1.0, 0.05)
	_i("heroes", "hero_first_arrival_ticks", "First hero after a hall (ticks)", int(P.hero_first_arrival_ticks), 1, 600)
	_i("heroes", "hero_cap_per_peasant", "One hero per N people", int(P.hero_cap_per_peasant), 1, 100)
	_i("heroes", "hero_cap_min", "Hero cap minimum", int(P.hero_cap_min), 0, 50)
	_i("heroes", "hero_over_cap_warnings", "Over-cap warnings before leaving", int(P.hero_over_cap_warnings), 0, 20)
	_i("heroes", "hero_over_cap_warning_gap", "Warning gap (ticks)", int(P.hero_over_cap_warning_gap), 1, 600)
	_i("heroes", "hero_leisure_cooldown", "Leisure cooldown (ticks)", int(P.hero_leisure_cooldown), 0, 600)
	_i("heroes", "hero_idle_min", "Idle breath min (ticks)", int(P.hero_idle_min), 0, 120)
	_i("heroes", "hero_idle_max", "Idle breath max (ticks)", int(P.hero_idle_max), 0, 120)
	_f("heroes", "hero_explore_continue_chance", "Scout presses on chance", float(P.hero_explore_continue_chance), 0.0, 1.0, 0.05)
	_i("heroes", "hero_aggro_radius", "Hero aggro radius", int(P.hero_aggro_radius), 0, 60)
	_i("heroes", "hero_alarm_radius", "Hero alarm radius", int(P.hero_alarm_radius), 0, 80)
	_i("heroes", "hero_search_radius", "Hero search radius", int(P.hero_search_radius), 1, 80)
	_i("heroes", "ranger_search_radius", "Ranger search radius", int(P.ranger_search_radius), 1, 120)
	_i("heroes", "hero_purse_target", "Hero purse target", K.HERO_PURSE_TARGET, 0, 500)
	_i("heroes", "hero_fatigue_max", "Hero fatigue max", K.HERO_FATIGUE_MAX, 1, 100)
	_i("heroes", "hero_rest_ticks", "Rest ticks", K.HERO_REST_TICKS, 1, 300)
	_i("heroes", "hero_carouse_ticks", "Carouse ticks", K.HERO_CAROUSE_TICKS, 1, 300)
	_i("heroes", "hero_pray_ticks", "Pray ticks", K.HERO_PRAY_TICKS, 1, 300)
	_i("heroes", "hero_hunt_ticks", "Hunt ticks", K.HERO_HUNT_TICKS, 1, 300)
	_i("heroes", "hero_protect_ticks", "Protect (tend wilds) ticks", K.HERO_PROTECT_TICKS, 1, 300)
	_i("heroes", "hero_xp_per_level", "XP per level (base)", K.HERO_XP_PER_LEVEL, 1, 1000)
	_f("heroes", "hero_xp_growth", "XP growth per level", K.HERO_XP_GROWTH, 1.0, 3.0, 0.05)
	_f("heroes", "hero_off_primary_xp", "Off-pursuit XP fraction", K.HERO_OFF_PRIMARY_XP, 0.0, 1.0, 0.05)
	_i("heroes", "hero_gear_max", "Gear per hero max", K.HERO_GEAR_MAX, 0, 20)
	_f("heroes", "bounty_distance_scale", "Bounty distance scale", K.BOUNTY_DISTANCE_SCALE, 1.0, 512.0, 1.0)
	_f("heroes", "bounty_hp_scale", "Bounty toughness scale", K.BOUNTY_HP_SCALE, 1.0, 512.0, 1.0)
	_f("heroes", "explore_distance_scale", "Explore bounty distance scale", K.EXPLORE_DISTANCE_SCALE, 1.0, 512.0, 1.0)
	for cls in K.HERO_CLASSES:
		var row: Dictionary = K.HERO_CLASSES[cls]
		_i("heroes", "hero_hp." + cls, _title(cls) + " health", int(row.hp), 1, 200, "live",
			"Applies to new heroes.")
	var weight_goals := []
	for cls in K.HERO_CLASSES:
		for g in K.HERO_CLASSES[cls].weights:
			if not weight_goals.has(g):
				weight_goals.append(g)
	for cls in K.HERO_CLASSES:
		var wrow: Dictionary = K.HERO_CLASSES[cls]
		for g in weight_goals:
			_i("heroes", "hero_weight." + cls + "." + g,
				_title(cls) + " — weighs " + _title(g), int(wrow.weights.get(g, 0)), 0, 40)
	for act in K.HERO_ACTIVITY_XP:
		_i("heroes", "hero_activity_xp." + act, "XP for " + _title(act),
			int(K.HERO_ACTIVITY_XP[act]), 0, 100)
	for cls in K.HERO_ACTIVITY_XP_OVERRIDES:
		for act in K.HERO_ACTIVITY_XP_OVERRIDES[cls]:
			_i("heroes", "hero_activity_xp_overrides." + cls + "." + act,
				_title(cls) + " XP for " + _title(act),
				int(K.HERO_ACTIVITY_XP_OVERRIDES[cls][act]), 0, 100)

	# Combat & units.
	_f("combat", "hero_base_accuracy", "Hero base accuracy", K.HERO_BASE_ACCURACY, 0.0, 1.0, 0.01)
	_f("combat", "hero_accuracy_per_level", "Hero accuracy per level", K.HERO_ACCURACY_PER_LEVEL, 0.0, 0.5, 0.01)
	_f("combat", "hero_accuracy_max", "Hero accuracy max", K.HERO_ACCURACY_MAX, 0.0, 1.0, 0.01)
	_i("combat", "hero_base_damage", "Hero base damage", K.HERO_BASE_DAMAGE, 0, 50)
	_i("combat", "hero_damage_level_step", "Hero +damage every N levels", K.HERO_DAMAGE_LEVEL_STEP, 1, 20)
	_f("combat", "guard_base_accuracy", "Guard base accuracy", K.GUARD_BASE_ACCURACY, 0.0, 1.0, 0.01)
	_f("combat", "guard_accuracy_per_level", "Guard accuracy per level", K.GUARD_ACCURACY_PER_LEVEL, 0.0, 0.5, 0.01)
	_f("combat", "guard_accuracy_max", "Guard accuracy max", K.GUARD_ACCURACY_MAX, 0.0, 1.0, 0.01)
	_i("combat", "guard_base_damage", "Guard base damage", K.GUARD_BASE_DAMAGE, 0, 50)
	_i("combat", "guard_damage_level_step", "Guard +damage every N levels", K.GUARD_DAMAGE_LEVEL_STEP, 1, 20)
	_f("combat", "monster_base_accuracy", "Monster base accuracy", K.MONSTER_BASE_ACCURACY, 0.0, 1.0, 0.01)
	_f("combat", "monster_accuracy_per_level", "Monster accuracy per level", K.MONSTER_ACCURACY_PER_LEVEL, 0.0, 0.5, 0.01)
	_f("combat", "monster_accuracy_max", "Monster accuracy max", K.MONSTER_ACCURACY_MAX, 0.0, 1.0, 0.01)
	_i("combat", "monster_base_damage", "Monster base damage", K.MONSTER_BASE_DAMAGE, 0, 50)
	_i("combat", "monster_damage_level_step", "Monster +damage every N levels", K.MONSTER_DAMAGE_LEVEL_STEP, 1, 20)
	_f("combat", "agent_speed", "Unit pace (tiles per tick)", float(P.agent_speed), 0.1, 10.0, 0.1,
		"live", "Applies to newly spawned units.")
	_i("combat", "flee_at", "Flee floor (HP)", int(P.flee_at), 1, 20)
	_f("combat", "hero_flee_base", "Hero flee share of health", float(P.hero_flee_base), 0.0, 0.9, 0.01)
	_f("combat", "hero_flee_jitter", "Hero flee jitter", float(P.hero_flee_jitter), 0.0, 0.5, 0.01)
	_f("combat", "monster_flee_base", "Monster flee share of health", float(P.monster_flee_base), 0.0, 0.9, 0.01)
	_f("combat", "monster_flee_jitter", "Monster flee jitter", float(P.monster_flee_jitter), 0.0, 0.5, 0.01)
	_i("combat", "den_hp", "Den health", int(P.den_hp), 1, 500, "live", "Applies to new dens.")
	_i("combat", "goblin_hp", "Goblin health", int(P.goblin_hp), 1, 200)
	_i("combat", "guard_hp", "Guard health", int(P.guard_hp), 1, 200)
	_i("combat", "peasant_hp", "Peasant health", int(P.peasant_hp), 1, 200)
	_i("combat", "bandit_hp", "Bandit health", int(P.bandit_hp), 1, 200)
	_i("combat", "den_heal_ticks", "Den heal every N ticks", K.DEN_HEAL_TICKS, 1, 120)
	_i("combat", "muster_food_cost", "Warband muster food cost", K.MUSTER_FOOD_COST, 0, 50)
	_i("combat", "min_warband", "Minimum warband size", K.MIN_WARBAND, 1, 30)
	_i("combat", "forage_carry", "Forage carry", K.FORAGE_CARRY, 0, 100)
	_i("combat", "gather_ticks", "Gather ticks", K.GATHER_TICKS, 1, 120)
	_i("combat", "guard_retrain_ticks", "Guard retrain (ticks)", int(P.guard_retrain_ticks), 1, 600)
	_i("combat", "guard_idle_min", "Guard idle min (ticks)", int(P.guard_idle_min), 0, 120)
	_i("combat", "guard_idle_max", "Guard idle max (ticks)", int(P.guard_idle_max), 0, 120)
	_i("combat", "guards_per_guardhouse", "Guards per guardhouse", K.GUARDS_PER_GUARDHOUSE, 0, 20)
	_i("combat", "guard_patrol_radius", "Guard patrol radius", K.GUARD_PATROL_RADIUS, 0, 40)
	_i("combat", "guard_patrol_wait", "Guard patrol wait (ticks)", K.GUARD_PATROL_WAIT, 0, 120)
	_i("combat", "guard_leash", "Guard leash from home", K.GUARD_LEASH, 0, 60)

	# Wildlife, dens & ecology.
	_i("weather", "den_hungry_food", "Den hungry at (food)", K.DEN_HUNGRY_FOOD, 0, 100)
	_i("weather", "den_start_food_min", "Den starting food min", K.DEN_START_FOOD_MIN, 0, 200)
	_i("weather", "den_start_food_max", "Den starting food max", K.DEN_START_FOOD_MAX, 0, 200)
	_f("weather", "den_spawn_chance", "Wild regrowth chance", K.DEN_SPAWN_CHANCE, 0.0, 1.0, 0.05)
	_i("weather", "den_wild_min", "New dens min distance from keep", K.DEN_WILD_MIN, 0, 80)
	_i("weather", "den_civ_clearance", "New dens clearance from buildings", K.DEN_CIV_CLEARANCE, 0, 40)
	_f("weather", "wild_spawn_chance", "Wild den spawn chance", float(P.wild_spawn_chance), 0.0, 1.0, 0.05)
	_i("weather", "den_migrate_ticks", "Starving den migrates after (ticks)", int(P.den_migrate_ticks), 1, 2000)
	_i("weather", "prey_regrow_ticks", "Prey larder regrows every N ticks", int(P.prey_regrow_ticks), 1, 600)
	_i("weather", "predator_upkeep_ticks", "Predator upkeep every N ticks", int(P.predator_upkeep_ticks), 1, 600)
	_i("weather", "wild_den_rest", "Wild den rest (ticks)", int(P.wild_den_rest), 0, 1000)
	_i("weather", "wild_den_food_start", "Wild den starting food", K.WILD_DEN_FOOD_START, 0, 100)
	_i("weather", "prey_food_cap", "Prey larder cap", K.PREY_FOOD_CAP, 0, 100)
	_i("weather", "predator_hungry_food", "Predator hunts at (food)", K.PREDATOR_HUNGRY_FOOD, 0, 100)
	_i("weather", "predator_starving_food", "Predator starving at (food)", K.PREDATOR_STARVING_FOOD, 0, 100)
	_f("weather", "den_mountain_preference", "Den mountain preference", float(P.den_mountain_preference), 0.0, 1.0, 0.05)
	_i("weather", "den_respawn_rest", "Den respawn rest (ticks)", int(P.den_respawn_rest), 0, 2000)
	_i("weather", "den_raid_rest", "Den raid rest (ticks)", int(P.den_raid_rest), 0, 2000)
	_i("weather", "den_muster_ticks", "Den muster every N ticks", int(P.den_muster_ticks), 1, 600)
	_f("weather", "lair_density_exponent", "Lair density exponent", K.LAIR_DENSITY_EXPONENT, 0.0, 3.0, 0.1, "restart",
		"Scales lair counts with map size, including enemies selected by Roll the Bones.")
	_i("weather", "farm_plunder", "Farm plundered per raid beat", K.FARM_PLUNDER, 0, 100)
	_i("weather", "house_plunder", "House plundered per raid beat", K.HOUSE_PLUNDER, 0, 100)
	_i("weather", "den_max_level", "Den max level", K.DEN_MAX_LEVEL, 1, 10)
	_i("weather", "raid_farm_sight", "Raiders spot farms within", K.RAID_FARM_SIGHT, 0, 80)
	_i("weather", "peasant_sight", "Monsters spot peasants within", K.PEASANT_SIGHT, 0, 80)
	_i("weather", "peasant_spawn_threat_radius", "Peasants shelter within", K.PEASANT_SPAWN_THREAT_RADIUS, 0, 40)
	_i("weather", "repair_threat_radius", "Emergency repair threat radius", K.REPAIR_THREAT_RADIUS, 0, 40)
	_i("weather", "repair_threat_amount", "Emergency repair amount", K.REPAIR_THREAT_AMOUNT, 0, 50)
	_i("weather", "repair_threat_every", "Emergency repair every N ticks", K.REPAIR_THREAT_EVERY, 1, 120)
	for species in K.CREATURE_STATS:
		var srow: Dictionary = K.CREATURE_STATS[species]
		_i("weather", "creature_stats." + species + ".hp", _title(species) + " health",
			int(srow.hp), 1, 200, "live", "Applies to new creatures.")
		_f("weather", "creature_stats." + species + ".speed", _title(species) + " pace",
			float(srow.speed), 0.1, 10.0, 0.1, "live", "Applies to new creatures.")
		_i("weather", "creature_stats." + species + ".carry", _title(species) + " carry",
			int(srow.carry), 0, 100)
	for kind in P.wild_spawn_weights:
		_i("weather", "wild_weight." + kind, _title(kind) + " spawn weight",
			int(P.wild_spawn_weights[kind]), 0, 100, "restart",
			"Relative chance when the wild regrows a den.")

	# Factions, plague & the unquiet.
	_i("factions", "tension_decay_ticks", "Tension drifts back every N ticks", int(P.tension_decay_ticks), 1, 2000)
	_i("factions", "claim_friction_ticks", "Claim friction every N ticks", int(P.claim_friction_ticks), 1, 1000)
	_i("factions", "den_claim_radius", "Den claim radius", int(P.den_claim_radius), 0, 40)
	_i("factions", "feud_ticks", "Feud rolls every N ticks", int(P.feud_ticks), 1, 1000)
	_i("factions", "kobold_theft_ticks", "Kobold theft every N ticks", int(P.kobold_theft_ticks), 1, 1000)
	_i("factions", "gnome_trade_ticks", "Gnome trade every N ticks", int(P.gnome_trade_ticks), 1, 1000)
	_i("factions", "gnome_trade_gold", "Gnome trade gold", int(P.gnome_trade_gold), 0, 100)
	_i("factions", "bandit_muster_ticks", "Bandit muster every N ticks", int(P.bandit_muster_ticks), 1, 1000)
	_i("factions", "bandit_take", "Bandit mug takes up to", int(P.bandit_take), 0, 200)
	_i("factions", "bandit_reach", "Bandit reach from camp", int(P.bandit_reach), 0, 80)
	_i("factions", "hag_curse_ticks", "Hag curse rolls every N ticks", int(P.hag_curse_ticks), 1, 1000)
	_i("factions", "hag_curse_duration", "Hag curse lasts (ticks)", int(P.hag_curse_duration), 1, 2000)
	_i("factions", "hag_reach", "Hag reach", int(P.hag_reach), 0, 80)
	_i("factions", "druid_pollution_limit", "Druid pollution limit", int(P.druid_pollution_limit), 0, 200)
	_i("factions", "graveyard_reach", "Graveyard draw radius", int(P.graveyard_reach), 0, 80)
	_i("factions", "graveyard_risk_ticks", "Graveyard risk every N ticks", int(P.graveyard_risk_ticks), 1, 600)
	_f("factions", "graveyard_risk_chance", "Graveyard rising chance", float(P.graveyard_risk_chance), 0.0, 1.0, 0.05)
	_i("factions", "grave_corpse_cap", "Corpse stock cap", int(P.grave_corpse_cap), 0, 100)
	_i("factions", "undead_loyalty_ticks", "Undead servant loyalty (ticks)", int(P.undead_loyalty_ticks), 1, 2000)
	_i("factions", "undead_army_cap", "Undead servant cap", int(P.undead_army_cap), 0, 20)
	_i("factions", "sewer_rat_ticks", "Sewer rats every N ticks", int(P.sewer_rat_ticks), 1, 1000)
	_i("factions", "sewer_rats_per_building", "Rats per sewer", int(P.sewer_rats_per_building), 0, 20)
	_i("factions", "rat_spoil", "Rats spoil (food)", int(P.rat_spoil), 0, 50)
	_i("factions", "plague_check_ticks", "Plague check every N ticks", int(P.plague_check_ticks), 1, 600)
	_f("factions", "plague_chance", "Plague base chance", float(P.plague_chance), 0.0, 1.0, 0.01)
	_f("factions", "plague_overcrowd_chance", "Plague per extra soul", float(P.plague_overcrowd_chance), 0.0, 0.5, 0.01)
	_i("factions", "plague_safe_base", "Safe population (base)", int(P.plague_safe_base), 0, 200)
	_i("factions", "plague_sewer_capacity", "Safe +per sewer", int(P.plague_sewer_capacity), 0, 100)
	_i("factions", "plague_graveyard_capacity", "Safe +per graveyard", int(P.plague_graveyard_capacity), 0, 100)
	for pair in K.FACTION_BASE_TENSION:
		var parts: PackedStringArray = str(pair).split("|")
		_i("factions", "faction_tension." + pair,
			_title(parts[0]) + " vs " + _title(parts[1]) + " (starts at)",
			int(K.FACTION_BASE_TENSION[pair]), -3, 3, "restart",
			"Seed tension for a new realm.")

	# Vision & fog.
	_f("vision", "keep_reveal", "Palace sight", K.KEEP_REVEAL, 0.0, 40.0, 0.5, "live",
		"Applies when a realm starts or fog is re-enabled.")
	_f("vision", "hero_reveal", "Hero sight", K.HERO_REVEAL, 0.0, 40.0, 0.5)
	_f("vision", "worker_reveal", "Worker sight", K.WORKER_REVEAL, 0.0, 40.0, 0.5)


# --- Loading / saving ---------------------------------------------------------

func _coerce(e: Dictionary, v):
	if e.is_empty():
		return null
	match String(e.kind):
		"int":
			if v is bool or not (v is int or v is float):
				return null
			return clampi(int(round(float(v))), int(e.min), int(e.max))
		"float":
			if v is bool or not (v is int or v is float):
				return null
			return clampf(float(v), float(e.min), float(e.max))
		"bool":
			if v is bool:
				return v
			return null
	return null


func _cfg_dict(cfg: ConfigFile) -> Dictionary:
	var out := {}
	for section in cfg.get_sections():
		for key in cfg.get_section_keys(section):
			var e: Dictionary = entry(key)
			if e.is_empty():
				continue
			var v = _coerce(e, cfg.get_value(section, key))
			if v != null:
				out[key] = v
	return out


func _read_cfg(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return {}
	return _cfg_dict(cfg)


func _parse_cfg_text(text: String) -> Dictionary:
	if text.strip_edges() == "":
		return {}
	var cfg := ConfigFile.new()
	if cfg.parse(text) != OK:
		return {}
	return _cfg_dict(cfg)


func _load_layers() -> void:
	values = code_defaults.duplicate()
	shipped_values = _read_cfg(shipped_path)
	for k in shipped_values:
		values[k] = shipped_values[k]
	user_values = {}
	if use_local_storage and _ls_available():
		user_values = _parse_cfg_text(_ls_get())
	if user_values.is_empty():
		user_values = _read_cfg(user_path)
	for k in user_values:
		values[k] = user_values[k]


func _recompute() -> void:
	values = code_defaults.duplicate()
	for k in shipped_values:
		values[k] = shipped_values[k]
	for k in user_values:
		values[k] = user_values[k]


func set_value(key: String, v) -> bool:
	var e: Dictionary = entry(key)
	if e.is_empty():
		return false
	var coerced = _coerce(e, v)
	if coerced == null:
		return false
	values[key] = coerced
	user_values[key] = coerced
	return true


func set_values(new_values: Dictionary) -> int:
	var n := 0
	for k in new_values:
		if set_value(k, new_values[k]):
			n += 1
	return n


func reset_user() -> void:
	user_values.clear()
	_recompute()


func reset_all_to_code() -> void:
	# Encode code defaults as the user layer so they override the shipped
	# file on the next load too.
	user_values.clear()
	for k in code_defaults:
		if not shipped_values.has(k) or shipped_values[k] != code_defaults[k]:
			user_values[k] = code_defaults[k]
	_recompute()


func reset_section(section: String) -> void:
	for k in section_keys(section):
		user_values.erase(k)
	_recompute()


func _format_value(e: Dictionary, v) -> String:
	match String(e.kind):
		"bool":
			return "true" if bool(v) else "false"
		"int":
			return str(int(v))
		_:
			var s := str(float(v))
			if not s.contains(".") and not s.contains("e"):
				s += ".0"
			return s


func serialize(dict_values: Dictionary, header := "") -> String:
	var lines := []
	if header != "":
		lines.append(header)
	var started := {}
	for e in schema:
		var key: String = e.key
		if not dict_values.has(key):
			continue
		var section: String = e.section
		if not started.has(section):
			if not lines.is_empty():
				lines.append("")
			lines.append("[%s]" % section)
			started[section] = true
		lines.append("%s=%s" % [key, _format_value(e, dict_values[key])])
	return "\n".join(lines) + "\n"


func export_text() -> String:
	return serialize(values,
		"; Realm Builder game settings (exported).\n; Drop this file at settings/game_settings.cfg in source control\n; and re-export the web build to ship these values as defaults.")


func save_export(path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ERR_CANT_OPEN
	f.store_string(export_text())
	f.close()
	return OK


func import_text(text: String) -> int:
	var parsed := _parse_cfg_text(text)
	user_values = parsed
	_recompute()
	return parsed.size()


func save_user() -> Error:
	var err: Error = OK
	var text := serialize(user_values)
	var f := FileAccess.open(user_path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
	else:
		err = ERR_CANT_OPEN
	if use_local_storage and _ls_available():
		_ls_set(text)
	return err


# --- Browser localStorage (web only; best-effort elsewhere) -------------------

func _ls_available() -> bool:
	return OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge")


func _ls_eval(code: String):
	if not _ls_available():
		return null
	var bridge = Engine.get_singleton("JavaScriptBridge")
	return bridge.call("eval", code, true)


func _ls_get() -> String:
	var v = _ls_eval("localStorage.getItem(%s)" % JSON.stringify(LS_KEY))
	if v == null:
		return ""
	return str(v)


func _ls_set(text: String) -> void:
	_ls_eval("localStorage.setItem(%s, %s)" % [JSON.stringify(LS_KEY), JSON.stringify(text)])


# --- Applying to the simulation ------------------------------------------------

func apply_to(kingdom, world, live_game: bool) -> void:
	# Scenario values sit over effective settings during application only.
	var overrides: Dictionary = kingdom.challenge_settings() if kingdom != null else {}
	if world != null and not live_game:
		world.configure(int(values.get("map_scale", 3)),
			int(values.get("base_size_x", 48)), int(values.get("base_size_y", 32)))
		for key in ["forest_blob_size", "swamp_blob_size", "mountain_blob_size",
				"mountain_blob_radius"]:
			world.set(key, values[key])
		# Blob counts are derived from the scale above unless the player
		# explicitly set them (the shipped file lists the scale-3 defaults
		# for reference, which must not pin the counts after a rescale).
		for key in ["forest_blobs", "swamp_blobs", "mountain_blobs"]:
			if user_values.has(key):
				world.set(key, values[key])
	for e in schema:
		var key: String = e.key
		var v = overrides.get(key, values.get(key, e.default))
		if key == "world_seed":
			continue
		if _apply_world_key(world, key, v, live_game):
			continue
		if not live_game and _apply_kingdom_key(kingdom, key, v):
			continue
		if live_game and String(e.scope) == "restart" and _is_restart_only_key(key):
			continue
		_apply_kingdom_key(kingdom, key, v)


func _is_restart_only_key(key: String) -> bool:
	return key.begins_with("building_size.") or key.begins_with("faction_tension.")


func _apply_world_key(world, key: String, v, live_game: bool) -> bool:
	if world == null:
		return false
	var world_keys := ["map_scale", "base_size_x", "base_size_y",
		"forest_blobs", "forest_blob_size", "swamp_blobs", "swamp_blob_size",
		"mountain_blobs", "mountain_blob_size", "mountain_blob_radius"]
	return world_keys.has(key)


func _apply_kingdom_key(kingdom, key: String, v) -> bool:
	if kingdom == null:
		return false
	if key == "fog_enabled":
		if kingdom.world != null:
			kingdom.set_fog_enabled(bool(v))
		else:
			kingdom.set("fog_enabled", bool(v))
		return true
	if key.begins_with("build_cost."):
		var kind := key.trim_prefix("build_cost.")
		kingdom.build_costs[kind] = int(v)
		return true
	if key.begins_with("building_health."):
		kingdom.building_health[key.trim_prefix("building_health.")] = int(v)
		return true
	if key.begins_with("building_size."):
		var rest := key.trim_prefix("building_size.")
		var kind := rest.get_slice(".", 0)
		var axis := rest.get_slice(".", 1)
		var cur: Vector2i = kingdom.building_sizes.get(kind, Vector2i.ONE)
		kingdom.building_sizes[kind] = Vector2i(
			int(v) if axis == "x" else cur.x, int(v) if axis == "y" else cur.y)
		return true
	if key.begins_with("build_tax."):
		var rest := key.trim_prefix("build_tax.")
		var kind := rest.get_slice(".", 0)
		var field := rest.get_slice(".", 1)
		if not kingdom.build_tax.has(kind):
			kingdom.build_tax[kind] = {"rate": 0, "cap": 0}
		kingdom.build_tax[kind][field] = int(v)
		return true
	if key.begins_with("hero_hp."):
		var cls := key.trim_prefix("hero_hp.")
		if kingdom.hero_classes.has(cls):
			kingdom.hero_classes[cls].hp = int(v)
		return true
	if key.begins_with("hero_weight."):
		var rest := key.trim_prefix("hero_weight.")
		var cls := rest.get_slice(".", 0)
		var goal := rest.substr(cls.length() + 1)
		if kingdom.hero_classes.has(cls):
			if not kingdom.hero_classes[cls].has("weights"):
				kingdom.hero_classes[cls].weights = {}
			kingdom.hero_classes[cls].weights[goal] = int(v)
		return true
	if key.begins_with("hero_activity_xp_overrides."):
		var rest := key.trim_prefix("hero_activity_xp_overrides.")
		var cls := rest.get_slice(".", 0)
		var act := rest.substr(cls.length() + 1)
		if not kingdom.hero_activity_xp_overrides.has(cls):
			kingdom.hero_activity_xp_overrides[cls] = {}
		kingdom.hero_activity_xp_overrides[cls][act] = int(v)
		return true
	if key.begins_with("hero_activity_xp."):
		kingdom.hero_activity_xp_rewards[key.trim_prefix("hero_activity_xp.")] = int(v)
		return true
	if key.begins_with("creature_stats."):
		var rest := key.trim_prefix("creature_stats.")
		var species := rest.get_slice(".", 0)
		var field := rest.substr(species.length() + 1)
		if kingdom.creature_stats.has(species):
			kingdom.creature_stats[species][field] = v
		return true
	if key.begins_with("wild_weight."):
		kingdom.wild_spawn_weights[key.trim_prefix("wild_weight.")] = int(v)
		return true
	if key.begins_with("faction_tension."):
		kingdom.faction_base_tension[key.trim_prefix("faction_tension.")] = int(v)
		return true
	if _has_property(kingdom, key):
		kingdom.set(key, v)
		return true
	return false
