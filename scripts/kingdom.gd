const AgentC = preload("res://scripts/agents.gd")
const WorldC = preload("res://scripts/world.gd")
const RollC = preload("res://scripts/roll_the_bones.gd")

var challenge: Dictionary = {}

# The wilderness is a scaled-up realm. Lair and creature counts follow the
# map's area so its denizens stay as dense as they were in the original world.
const LAIR_DENSITY_EXPONENT := 1.5
const MAP_AREA_SCALE := pow(WorldC.MAP_SCALE, LAIR_DENSITY_EXPONENT)

const FARM_COST := 30
const HOUSE_COST := 45
const START_GOLD := 500
const START_POP := 5
# The population is abstract; only a handful of bodies need to walk the map.
const PEASANT_AGENT_CAP := 4
const EVENT_LOG_MAX := 300

const FARM_WORK_TICKS := 2
const FARM_CARRY := 8
const FARM_WORKERS_PER_FARM := 2
const FARM_CAPACITY_POP := 5
const HOUSE_CAPACITY_POP := 5
const GROWTH_FOOD := 16
const BUILD_WORK_TICKS := 4
const REPAIR_AMOUNT := 5
const TAX_RATE_TICKS := 4
const HOUSE_TAX_CAP := 15

# Buildings that owe the crown taxes: rate per accrual round, purse cap.
# Shrines, guardhouses, and training halls are crown service — they earn
# nothing. Farms pay a tithe on top of feeding the realm; markets earn best.
const BUILD_TAX := {
	"farm": {"rate": 1, "cap": 6},
	"house": {"rate": 1, "cap": HOUSE_TAX_CAP},
	"tavern": {"rate": 2, "cap": 20},
	"market": {"rate": 3, "cap": 30},
}

const GUARDHOUSE_COST := 100
const TRAINING_HALL_COST := 150
const GUARDS_PER_GUARDHOUSE := 2
const GUARD_PATROL_RADIUS := 6
const GUARD_PATROL_WAIT := 3
# Guards defend the realm, not the wilds: they never stray farther than
# this from the keep — or from their own guardhouse, whose beat they
# patrol — whatever they are chasing. Clearing dens is hero work.
const GUARD_LEASH := 10
const DEN_HUNGRY_FOOD := 4
# Dens do not all start equally provisioned. A varied larder means warbands
# grow hungry — and march — on different clocks instead of as one host.
const DEN_START_FOOD_MIN := 4
const DEN_START_FOOD_MAX := 16
# Raiders go for the food first: a farm within this range is "in sight" and
# draws the warband. With no farm in sight they fall on the nearest standing
# building instead. The Palace is never a raiding target.
const RAID_FARM_SIGHT := 18
# Peasants are fair game too: monsters notice the realm's workers within this
# range and will fall on them instead of (or alongside) the buildings.
const PEASANT_SIGHT := 8
# Peasants still attempt repairs with raiders close, but only hasty emergency
# patching is safe: it is much slower than normal work and cannot outpace a
# raider hammering at the walls.
const REPAIR_THREAT_RADIUS := 4
const REPAIR_THREAT_AMOUNT := 1
const REPAIR_THREAT_EVERY := 4
# Purposes that must actually reach their target before entering or working.
const ARRIVAL_PURPOSES := [AgentC.FARM, AgentC.BUILD, AgentC.REPAIR,
	AgentC.COLLECT, AgentC.TERRAIN, AgentC.RAID, AgentC.ASSAULT,
	AgentC.ASSIST, AgentC.RECRUIT, AgentC.SHOP, AgentC.GEAR,
	AgentC.REST, AgentC.PRAY, AgentC.CAROUSE, AgentC.TREASURE]
# Villagers shelter from a warband camped on the keep: apart from the crown's
# last worker, no new peasants emerge while a hostile is this close to home.
const PEASANT_SPAWN_THREAT_RADIUS := 6
const RAIDABLE_KINDS := ["farm", "house", "guardhouse", "training_hall",
	"tavern", "market", "shrine", "blacksmith", "wizard_tower", "ranger_hut",
	"mead_hall", "herbalist_grove", "graveyard", "sewers"]
# The wild regrows lairs: spawn-window chance, minimum distance from the
# keep, and clearance required from any building.
const DEN_SPAWN_CHANCE := 0.65
const DEN_WILD_MIN := 12
const DEN_CIV_CLEARANCE := 8

const FARM_PLUNDER := 6
const HOUSE_PLUNDER := 8
const DEN_MAX_LEVEL := 3
const DEN_SEED_COUNT := 3 * MAP_AREA_SCALE

# Goblin behavior tuning (all overridable vars for tests/tuning).
const MIN_WARBAND := 2
const FORAGE_CARRY := 5
const GATHER_TICKS := 4
const DEN_HEAL_TICKS := 6
const MUSTER_FOOD_COST := 2

const TAVERN_COST := 125
const MARKET_COST := 150
const SHRINE_COST := 175

# M7.1 — the remaining halls of the realm. Their produce is mostly indirect
# (gear, mana, morale, herbs, charted land), so it lives in the hall rows
# below rather than in the tax table.
const BLACKSMITH_COST := 200
const WIZARD_TOWER_COST := 300
const RANGER_HUT_COST := 150
const MEAD_HALL_COST := 225
const HERBALIST_GROVE_COST := 175

# M7.3 — the double-edged halls and diplomacy. The graveyard is corpse
# storage that draws a necromancer but risks unquiet dead; sewers keep fever
# down but draw rats from the filth. Tribute buys temporary peace.
const GRAVEYARD_COST := 250
const SEWERS_COST := 200
const TRIBUTE_COST := 25
const TRIBUTE_TICKS := 200

const BUILDING_SIZES := {
	"farm": Vector2i(1, 1),
	"house": Vector2i(1, 1),
	"guardhouse": Vector2i(2, 2),
	"training_hall": Vector2i(3, 2),
	"tavern": Vector2i(3, 2),
	"market": Vector2i(3, 2),
	"shrine": Vector2i(3, 2),
	"blacksmith": Vector2i(3, 2),
	"wizard_tower": Vector2i(2, 3),
	"ranger_hut": Vector2i(3, 2),
	"mead_hall": Vector2i(3, 2),
	"herbalist_grove": Vector2i(3, 2),
	"graveyard": Vector2i(3, 2),
	"sewers": Vector2i(1, 1),
	"castle": Vector2i(5, 5),
}
const BUILDING_PADDING := 2

const BUILD_COSTS := {
	"farm": FARM_COST,
	"house": HOUSE_COST,
	"guardhouse": GUARDHOUSE_COST,
	"training_hall": TRAINING_HALL_COST,
	"tavern": TAVERN_COST,
	"market": MARKET_COST,
	"shrine": SHRINE_COST,
	"blacksmith": BLACKSMITH_COST,
	"wizard_tower": WIZARD_TOWER_COST,
	"ranger_hut": RANGER_HUT_COST,
	"mead_hall": MEAD_HALL_COST,
	"herbalist_grove": HERBALIST_GROVE_COST,
	"graveyard": GRAVEYARD_COST,
	"sewers": SEWERS_COST,
}

const BUILDING_HEALTH := {
	"castle": 300,
	"farm": 30,
	"house": 30,
	"guardhouse": 80,
	"training_hall": 80,
	"tavern": 70,
	"market": 70,
	"shrine": 90,
	"blacksmith": 80,
	"wizard_tower": 80,
	"ranger_hut": 70,
	"mead_hall": 70,
	"herbalist_grove": 70,
	"graveyard": 80,
	"sewers": 60,
}

# M6.3 — terrain actions. Drained marsh becomes farmland; cleared woods
# become open ground. Both leave a mark on the wilds (pollution), which is
# what druids read as a desecration.
const DRAIN_COST := 25
const CLEAR_COST := 15
# Ordering the work only buys the attempt; peasants (or a helpful hero) must
# invest labour ticks before the land actually changes.
const TERRAIN_WORK_TICKS := 4

# M4 — heroes & attraction (the indirect-control core). Heroes arrive on
# their own, score the world against their personality table, and act on
# their own judgment. The player nudges with buildings, gold, and bounty
# flags — never commands. Adding a class is a content row, not code.
# Base stats are tuned so a fresh hero can handle a small goblin mob
# (2-3 raiders): goblins hit for 1 each per round, while a level-1 hero
# lands a heavier swing only about 40% of the time and breaks off to heal
# before dying.
const HERO_CLASSES := {
	"rogue": {
		"title": "Rogue",
		"attracted_by": ["tavern", "sewers"],
		"hp": 8,
		"weights": {"bounty": 10, "treasure": 9, "smite_evil": 1, "assist": 0,
			"hunt": 4, "pray": 0, "carouse": 3},
	},
	"warrior": {
		"title": "Warrior",
		"attracted_by": ["training_hall", "blacksmith"],
		"hp": 11,
		"weights": {"bounty": 8, "treasure": 4, "smite_evil": 3, "assist": 3,
			"hunt": 3, "pray": 1, "carouse": 2},
	},
	"paladin": {
		"title": "Paladin",
		"attracted_by": "shrine",
		"hp": 14,
		"weights": {"bounty": 3, "treasure": 0, "smite_evil": 9, "assist": 4,
			"hunt": 0, "pray": 6, "carouse": 0},
	},
	# M7.1: the druid finally has a hall of its own; the herbalist grove
	# draws them instead of the shrine. Their heart is in the wilds.
	"druid": {
		"title": "Druid",
		"attracted_by": "herbalist_grove",
		"hp": 10,
		"weights": {"bounty": 0, "treasure": 0, "smite_evil": 2, "assist": 1,
			"hunt": 0, "pray": 3, "carouse": 0, "protect": 9},
	},
	# M7.1 — the rest of the halls' folk. Their quirks are content weights
	# on the existing goal table; unique mechanics (dwarven repair, wizard
	# scrolls) can layer on later without new rows.
	"dwarf": {
		"title": "Dwarf Craftsman",
		"attracted_by": "blacksmith",
		"hp": 12,
		"weights": {"bounty": 2, "treasure": 3, "smite_evil": 3, "assist": 8,
			"hunt": 0, "pray": 0, "carouse": 2},
	},
	"wizard": {
		"title": "Wizard",
		"attracted_by": "wizard_tower",
		"hp": 8,
		"weights": {"bounty": 2, "treasure": 4, "smite_evil": 8, "assist": 1,
			"hunt": 0, "pray": 2, "carouse": 0, "explore": 4},
	},
	"ranger": {
		"title": "Ranger",
		"attracted_by": "ranger_hut",
		"hp": 10,
		"weights": {"bounty": 2, "treasure": 2, "smite_evil": 3, "assist": 2,
			"hunt": 2, "pray": 0, "carouse": 1, "protect": 2, "explore": 16},
	},
	"barbarian": {
		"title": "Barbarian",
		"attracted_by": "mead_hall",
		"hp": 13,
		"weights": {"bounty": 9, "treasure": 4, "smite_evil": 4, "assist": 1,
			"hunt": 2, "pray": 0, "carouse": 4},
	},
	# M7.3: the shady late game. The necromancer is drawn by grave ground,
	# smites evil in its own fashion, and turns stored corpses into temporary
	# servants while the realm has a graveyard.
	"necromancer": {
		"title": "Necromancer",
		"attracted_by": "graveyard",
		"hp": 10,
		"weights": {"bounty": 2, "treasure": 4, "smite_evil": 9, "assist": 0,
			"hunt": 1, "pray": 0, "carouse": 0, "explore": 5},
	},
}
# Ventures outrank leisure, leisure outranks idle strolling; ties break
# toward the earlier entry.
const HERO_GOAL_PRIORITY := ["rest", "leave", "gear", "shop", "smite",
	"bounty", "explore_bounty", "treasure", "protect", "hunt", "pray", "carouse",
	"explore", "assist", "patrol"]

# M7.1 — hall production pacing. Stocks are per-building; the globals only
# total what the realm has produced for the inspector and tests.
const GEAR_FORGE_TICKS := 45
const GEAR_STOCK_CAP := 6
const MANA_TRICKLE_TICKS := 30
const MANA_STOCK_CAP := 9
const TOWER_SCRY_TICKS := 60
const TOWER_REVEAL := 6.0
const RANGER_WATCH_TICKS := 45
const RANGER_REVEAL := 5.0
const MEAD_BREW_TICKS := 40
const MEAD_STOCK_CAP := 9
const HERB_GROW_TICKS := 40
const HERB_STOCK_CAP := 9
const HERB_CURE_TICKS := 60

const HERO_PURSE_TARGET := 10
const HERO_FATIGUE_MAX := 5
const HERO_REST_TICKS := 10
# Errands are quick, but an evening in the tavern, a quiet hour at the
# shrine, and a spot of hunting all take a little time — heroes settle
# in rather than snapping an action off in a single tick.
const HERO_CAROUSE_TICKS := 8
const HERO_PRAY_TICKS := 6
const HERO_HUNT_TICKS := 4
const HERO_PROTECT_TICKS := 5
const HERO_XP_PER_LEVEL := 11
# Each level's price carries a small exponential kick on top of the linear
# step, so early levels stay quick but veterans take longer to advance.
const HERO_XP_GROWTH := 1.25
# A fresh hero is not a guaranteed hit. Accuracy climbs with level; damage
# rises much more slowly than it used to, so veteran power is not raw DPS.
const HERO_BASE_ACCURACY := 0.40
const HERO_ACCURACY_PER_LEVEL := 0.05
const HERO_ACCURACY_MAX := 0.90
const HERO_BASE_DAMAGE := 4
const HERO_DAMAGE_LEVEL_STEP := 3
# Guards and hostile raiders (monsters) are not guaranteed hits either:
# they roll accuracy like heroes, so a lone guard or raider can miss.
const GUARD_BASE_ACCURACY := 0.40
const GUARD_ACCURACY_PER_LEVEL := 0.00
const GUARD_ACCURACY_MAX := 0.90
const GUARD_BASE_DAMAGE := 1
const GUARD_DAMAGE_LEVEL_STEP := 1
const MONSTER_BASE_ACCURACY := 0.40
const MONSTER_ACCURACY_PER_LEVEL := 0.00
const MONSTER_ACCURACY_MAX := 0.90
const MONSTER_BASE_DAMAGE := 1
const MONSTER_DAMAGE_LEVEL_STEP := 1
# Common aliases for the same knobs.
const GUARD_ACCURACY := 0.40
const GUARD_ACC := 0.40
const MONSTER_ACCURACY := 0.40
const MONSTER_ACC := 0.40
const GOBLIN_ACCURACY := 0.40
const GOBLIN_BASE_ACCURACY := 0.40
const BANDIT_ACCURACY := 0.40
const RAT_ACCURACY := 0.40
const HOSTILE_ACCURACY := 0.40
const MOB_ACCURACY := 0.40
const ENEMY_ACCURACY := 0.40
# M7.2 — heroes learn by doing. A class's primary pursuit teaches the full
# lesson; everything else is a dabble worth only a fraction, so a rogue
# grows by gambling and a ranger by exploring, not by trying everything.
# Combat XP is still paid separately on kills and den clears.
const HERO_ACTIVITY_XP := {
	"explore": 4, "protect": 4, "hunt": 4, "treasure": 4,
	"assist": 4, "carouse": 4,
}
# Some classes are slower studies at their signature venture: a ranger
# learns less from a single stretch of exploration than other scouts.
const HERO_ACTIVITY_XP_OVERRIDES := {
	"ranger": {"explore": 2},
}
const HERO_OFF_PRIMARY_XP := 0.25
const HERO_CORE_ACTIVITY := {
	"rogue": "carouse",
	"warrior": "bounty", # fighting is their core; combat XP already pays
	"paladin": "smite",
	"druid": "protect",
	"dwarf": "assist",
	"wizard": "explore",
	"ranger": "explore",
	"barbarian": "bounty",
	"necromancer": "smite",
}
# Gear is bought from the blacksmith's forged stock, one point at a time.
const GEAR_COST := 8
const HERO_GEAR_MAX := 4
const BOUNTY_FEE := 20
const BOUNTY_OVERHEAD := 2 # the posting office's cut; the rest lands on the flag
# A flag is judged by the trip and the fight, not the purse alone. Distance
# and a lair's strength dilute the reward's pull; a shorter walk of unknown
# ground is easier to sell than a long one.
const BOUNTY_DISTANCE_SCALE := 64.0
const BOUNTY_HP_SCALE := 48.0
const EXPLORE_DISTANCE_SCALE := 32.0

# M5 — exploration & fog of war. The map starts dark; the keep charts its
# surroundings at the start, and heroes (keen eyes, long roam) and the
# realm's workers chart more as they move. Charted ground stays revealed
# permanently — no re-dimming. Goblins reveal nothing; the wild keeps its
# secrets. Fog is presentation plus a build gate: the wilds are simulated
# the same as ever, only unseen. Radii are vars so tests can tweak them.
const KEEP_REVEAL := 10.0
const HERO_REVEAL := 4.0
const WORKER_REVEAL := 2.0

# --- Live tuning overrides ---------------------------------------------------
# The uppercase consts above stay as the code defaults (tests and tooling read
# them straight off the script). The lowercase vars below mirror them and are
# what the simulation actually reads, so scripts/game_settings.gd can apply
# shipped/user settings before attach_world() (pre-game) or mid-game (live)
# without touching constants. Keep the two in sync: settings_test asserts it.
var start_gold: int = START_GOLD
var start_pop: int = START_POP
var peasant_agent_cap: int = PEASANT_AGENT_CAP
var event_log_max: int = EVENT_LOG_MAX
var farm_work_ticks: int = FARM_WORK_TICKS
var farm_carry: int = FARM_CARRY
var farm_workers_per_farm: int = FARM_WORKERS_PER_FARM
var farm_capacity_pop: int = FARM_CAPACITY_POP
var house_capacity_pop: int = HOUSE_CAPACITY_POP
var growth_food: int = GROWTH_FOOD
var build_work_ticks: int = BUILD_WORK_TICKS
var repair_amount: int = REPAIR_AMOUNT
var tax_rate_ticks: int = TAX_RATE_TICKS
var guards_per_guardhouse: int = GUARDS_PER_GUARDHOUSE
var guard_patrol_radius: int = GUARD_PATROL_RADIUS
var guard_patrol_wait: int = GUARD_PATROL_WAIT
var guard_leash: int = GUARD_LEASH
var den_hungry_food: int = DEN_HUNGRY_FOOD
var den_start_food_min: int = DEN_START_FOOD_MIN
var den_start_food_max: int = DEN_START_FOOD_MAX
var raid_farm_sight: int = RAID_FARM_SIGHT
var peasant_sight: int = PEASANT_SIGHT
var repair_threat_radius: int = REPAIR_THREAT_RADIUS
var repair_threat_amount: int = REPAIR_THREAT_AMOUNT
var repair_threat_every: int = REPAIR_THREAT_EVERY
var peasant_spawn_threat_radius: int = PEASANT_SPAWN_THREAT_RADIUS
var den_spawn_chance: float = DEN_SPAWN_CHANCE
var den_wild_min: int = DEN_WILD_MIN
var den_civ_clearance: int = DEN_CIV_CLEARANCE
var farm_plunder: int = FARM_PLUNDER
var house_plunder: int = HOUSE_PLUNDER
var den_max_level: int = DEN_MAX_LEVEL
var min_warband: int = MIN_WARBAND
var forage_carry: int = FORAGE_CARRY
var gather_ticks: int = GATHER_TICKS
var den_heal_ticks: int = DEN_HEAL_TICKS
var muster_food_cost: int = MUSTER_FOOD_COST
var terrain_work_ticks: int = TERRAIN_WORK_TICKS
var gear_forge_ticks: int = GEAR_FORGE_TICKS
var gear_stock_cap: int = GEAR_STOCK_CAP
var mana_trickle_ticks: int = MANA_TRICKLE_TICKS
var mana_stock_cap: int = MANA_STOCK_CAP
var tower_scry_ticks: int = TOWER_SCRY_TICKS
var tower_reveal: float = TOWER_REVEAL
var ranger_watch_ticks: int = RANGER_WATCH_TICKS
var ranger_reveal: float = RANGER_REVEAL
var mead_brew_ticks: int = MEAD_BREW_TICKS
var mead_stock_cap: int = MEAD_STOCK_CAP
var herb_grow_ticks: int = HERB_GROW_TICKS
var herb_stock_cap: int = HERB_STOCK_CAP
var herb_cure_ticks: int = HERB_CURE_TICKS
var hero_purse_target: int = HERO_PURSE_TARGET
var hero_fatigue_max: int = HERO_FATIGUE_MAX
var hero_rest_ticks: int = HERO_REST_TICKS
var hero_carouse_ticks: int = HERO_CAROUSE_TICKS
var hero_pray_ticks: int = HERO_PRAY_TICKS
var hero_hunt_ticks: int = HERO_HUNT_TICKS
var hero_protect_ticks: int = HERO_PROTECT_TICKS
var hero_xp_per_level: int = HERO_XP_PER_LEVEL
var hero_xp_growth: float = HERO_XP_GROWTH
var hero_base_accuracy: float = HERO_BASE_ACCURACY
var hero_accuracy_per_level: float = HERO_ACCURACY_PER_LEVEL
var hero_accuracy_max: float = HERO_ACCURACY_MAX
var hero_base_damage: int = HERO_BASE_DAMAGE
var hero_damage_level_step: int = HERO_DAMAGE_LEVEL_STEP
var guard_base_accuracy: float = GUARD_BASE_ACCURACY
var guard_accuracy_per_level: float = GUARD_ACCURACY_PER_LEVEL
var guard_accuracy_max: float = GUARD_ACCURACY_MAX
var guard_base_damage: int = GUARD_BASE_DAMAGE
var guard_damage_level_step: int = GUARD_DAMAGE_LEVEL_STEP
var monster_base_accuracy: float = MONSTER_BASE_ACCURACY
var monster_accuracy_per_level: float = MONSTER_ACCURACY_PER_LEVEL
var monster_accuracy_max: float = MONSTER_ACCURACY_MAX
var monster_base_damage: int = MONSTER_BASE_DAMAGE
var monster_damage_level_step: int = MONSTER_DAMAGE_LEVEL_STEP
var hero_off_primary_xp: float = HERO_OFF_PRIMARY_XP
var gear_cost: int = GEAR_COST
var hero_gear_max: int = HERO_GEAR_MAX
var bounty_fee: int = BOUNTY_FEE
var bounty_overhead: int = BOUNTY_OVERHEAD
var bounty_distance_scale: float = BOUNTY_DISTANCE_SCALE
var bounty_hp_scale: float = BOUNTY_HP_SCALE
var explore_distance_scale: float = EXPLORE_DISTANCE_SCALE
var keep_reveal: float = KEEP_REVEAL
var hero_reveal: float = HERO_REVEAL
var worker_reveal: float = WORKER_REVEAL
var wild_den_food_start: int = WILD_DEN_FOOD_START
var prey_food_cap: int = PREY_FOOD_CAP
var predator_hungry_food: int = PREDATOR_HUNGRY_FOOD
var predator_starving_food: int = PREDATOR_STARVING_FOOD
var lair_density_exponent: float = LAIR_DENSITY_EXPONENT
var map_area_scale: float = MAP_AREA_SCALE
var den_seed_count: float = DEN_SEED_COUNT
var building_padding_tiles: int = BUILDING_PADDING
var agent_speed: float = AgentC.SPEED
var flee_at: int = AgentC.FLEE_AT
var hero_flee_base: float = AgentC.HERO_FLEE_BASE
var hero_flee_jitter: float = AgentC.HERO_FLEE_JITTER
var monster_flee_base: float = AgentC.MONSTER_FLEE_BASE
var monster_flee_jitter: float = AgentC.MONSTER_FLEE_JITTER
# Table overrides: deep copies of the const tables so settings can retune
# individual rows without mutating the script-level defaults.
var build_costs: Dictionary = BUILD_COSTS.duplicate(true)
var building_health: Dictionary = BUILDING_HEALTH.duplicate(true)
var building_sizes: Dictionary = BUILDING_SIZES.duplicate(true)
var build_tax: Dictionary = BUILD_TAX.duplicate(true)
var hero_classes: Dictionary = HERO_CLASSES.duplicate(true)
var creature_stats: Dictionary = CREATURE_STATS.duplicate(true)
var faction_base_tension: Dictionary = FACTION_BASE_TENSION.duplicate(true)
var hero_activity_xp_rewards: Dictionary = HERO_ACTIVITY_XP.duplicate(true)
var hero_activity_xp_overrides: Dictionary = HERO_ACTIVITY_XP_OVERRIDES.duplicate(true)

var gold: int = START_GOLD
var pop: int = START_POP
var pop_cap: int = START_POP
var farms: int = 0
var houses: int = 0
var tick: int = 0
# Scrollback for the UI event log: every announcement lands here (the setter
# on `last_event` below appends it), capped so a long game cannot grow it
# without bound. `id` is monotonic so views can append incrementally even
# when old entries rotate out.
var event_log: Array = []
var event_seq: int = 0
var combat_feedback: Array = []
var last_event: String = "":
	set(value):
		last_event = value
		if value != "":
			event_seq += 1
			event_log.append({"id": event_seq, "tick": tick, "text": value})
			if event_log.size() > event_log_max:
				event_log.pop_front()
var world
var _edge_cache := []
var _edge_cache_version := -1
var buildings := {}
var building_padding := true
var building_footprints := true
var unit_collision := true
var seed_starting_buildings := true
# Tile -> origin index. Building dictionaries are still the source of truth;
# the cache rebuilds whenever the count or footprint mode changes, so direct
# test fixtures and normal construction both stay correct.
var _building_tile_index := {}
var _building_index_count := -1
var _building_index_footprints := true
var keep_pos := Vector2i.ZERO
var agents := []
var collector = null
var food_delivered := 0
var growth_mark := 0
var shortage_mark := 0
var shortage_grace := 20
var deliveries := 0
var tax_collected := 0
var tax_deposited := 0

# The keep's household scrapes together a slow trickle of coin (per minute
# of normal time), so a realm that spends its last gold on the wrong
# building can still dig itself out. Vars so tests/tuning can adjust.
var keep_trickle := 5
var keep_trickle_ticks := 60

# M3 — goblins & guards. Dens prefer mountain edges but will squat anywhere
# in the wilds; goblins live there and run weighted-random behavior states
# (lurk/wander/prowl/forage), while the den overlays a weighted mood
# (lurk/prowl/forage/raid) on the idle warband. Guards from guardhouses
# intercept them. All knobs are vars so tests (and later tuning) can adjust
# them without touching constants.
var dens := {} # tile -> {level, hp, food, gold, intent, intent_left, next_muster}
var raids_enabled := true
var den_raid_rest := 80
var den_muster_ticks := 30
var guard_retrain_ticks := 60
var guard_idle_min := 5
var guard_idle_max := 10
var den_intent_weights := {} # optional override; empty = hunger-driven
var dens_max := 5 * map_area_scale
var den_respawn_rest := 220
var den_respawn_rest_left := 0
var dens_spawned := 0
# Chance that a new lair takes a mountain shoulder rather than wild ground.
# Hills are the favourite, but a warband that finds no open shoulder will
# dig in wherever the realm is far away.
var den_mountain_preference := 0.7
var den_hp := 12
var goblin_hp := 4
var guard_hp := 6
var peasant_hp := 3
var rng := RandomNumberGenerator.new()
var raids_launched := 0
var dens_cleared := 0
var buildings_razed := 0
var buildings_demolished := 0
var repairs_done := 0
var peasants_lost := 0
var guards_fallen := 0
var intents_seen := {}
var _removals := []

# M6.1 — ecology. Dens are content rows: where they can squat, what units
# they raise, and what they eat. Goblins are one row among many; prey dens
# regrow their larder from the land, predator dens hunt other dens' stores
# (den-stock predation — no wild unit combat in this chunk). Every wild den
# tracks unmet needs: a long-empty larder migrates the den or starves it.
# All knobs are vars so tests and tuning can adjust them.
const DEN_KINDS := {
	"goblin_den": {
		"title": "Goblin Den",
		"faction": "goblinkin",
		"hostile": true,
		# Preferred squat, not a hard requirement: goblins also take any
		# reachable wild ground when no hill shoulder is open.
		"site": "mountain_edge",
		"spies_as": "A goblin den is spied in the wilds!",
	},
	"rabbit_warren": {
		"title": "Rabbit Warren",
		"faction": "wilders",
		"hostile": false,
		"site": "grass",
		"role": "prey",
		"unit": "rabbit",
		"spies_as": "A warren of rabbits is spied in the meadows!",
	},
	"wolf_den": {
		"title": "Wolf Den",
		"faction": "wilders",
		"hostile": false,
		"site": "forest",
		"role": "predator",
		"unit": "wolf",
		"diet": ["rabbit_warren"],
		"habitat": {"terrain": "forest", "min": 3, "radius": 6},
		"fallback": "farm", # warrens gone: packs raid farm stores
		"spies_as": "A wolf den is spied in the deep woods!",
	},
	"spider_den": {
		"title": "Giant Spider Nest",
		"faction": "wilders",
		"hostile": false,
		"site": "forest",
		"role": "predator",
		"unit": "spider",
		"diet": ["goblin_den"],
		"habitat": {"terrain": "forest", "min": 3, "radius": 6},
		"spies_as": "A giant spider nest is spied in the woods!",
	},
	# M6.3: the marsh chain — frogs breed in the bogs, owlbears stalk the
	# frogs, and draining the wet ground collapses both in turn.
	"frog_den": {
		"title": "Frog Pond",
		"faction": "swampfolk",
		"hostile": false,
		"site": "swamp",
		"role": "prey",
		"unit": "frog",
		"habitat": {"terrain": "swamp", "min": 3, "radius": 6},
		"spies_as": "A chorus of frogs is heard in the marsh!",
	},
	"owlbear_den": {
		"title": "Owlbear Den",
		"faction": "wilders",
		"hostile": false,
		"site": "forest",
		"role": "predator",
		"unit": "owlbear",
		"diet": ["frog_den"],
		"fallback": "farm", # frogs gone: owlbears range toward the farms
		"habitat": {"terrain": "forest", "min": 3, "radius": 6},
		"spies_as": "An owlbear's screech echoes from the deep woods!",
	},
	# M6.2 factions: the hills hold old enemies — kobold burrows and gnome
	# enclaves squabble over the same ridges — while bandit camps squat by
	# the roads and hag covens haunt the deep woods.
	"kobold_den": {
		"title": "Kobold Burrow",
		"faction": "kobolds",
		"hostile": false,
		"site": "mountain_edge",
		"role": "thief",
		"spies_as": "A kobold burrow is spied in the hills!",
	},
	"gnome_enclave": {
		"title": "Gnome Enclave",
		"faction": "gnomes",
		"hostile": false,
		"site": "mountain_edge",
		"role": "trader",
		"spies_as": "A gnome enclave is spied in the hills!",
	},
	"bandit_camp": {
		"title": "Bandit Camp",
		"faction": "bandits",
		"hostile": true,
		"site": "grass",
		"role": "raider",
		"spies_as": "A bandit camp is spied by the road!",
	},
	"hag_coven": {
		"title": "Hag Coven",
		"faction": "hags",
		"hostile": true,
		"site": "forest",
		"role": "curser",
		"habitat": {"terrain": "forest", "min": 3, "radius": 6},
		"spies_as": "A hag coven is spied in the deep woods!",
	},
}

# M6.2 — faction tension. A symmetric -3..+3 ledger per pair (positive =
# alliance-lean), seeded from content-design and shifted by events, drifting
# back toward indifference. Keys sort the two faction ids so the pair is
# order-independent.
const FACTION_BASE_TENSION := {
	"goblinkin|kobolds": 1,
	"goblinkin|gnomes": -3,
	"goblinkin|bandits": 1,
	"goblinkin|hags": 0,
	"goblinkin|wilders": -1,
	"goblinkin|unquiet": 1,
	"kobolds|gnomes": -3,
	"kobolds|bandits": 0,
	"kobolds|hags": 0,
	"kobolds|wilders": 0,
	"kobolds|unquiet": -1,
	"gnomes|bandits": -1,
	"gnomes|hags": -1,
	"gnomes|wilders": 1,
	"gnomes|unquiet": -2,
	"bandits|hags": 1,
	"bandits|wilders": 0,
	"bandits|unquiet": 0,
	"hags|wilders": 1,
	"hags|unquiet": 1,
	"wilders|unquiet": -2,
}

# Per-species agent stats: pace and constitution (creatures are not
# combatants in this chunk, but the agent layer wants both).
const CREATURE_STATS := {
	"rabbit": {"speed": 2.2, "hp": 1, "carry": 2},
	"wolf": {"speed": 3.0, "hp": 3, "carry": 3},
	"spider": {"speed": 2.0, "hp": 3, "carry": 2},
	"frog": {"speed": 1.7, "hp": 1, "carry": 2},
	"owlbear": {"speed": 2.4, "hp": 15, "carry": 4},
}

const WILD_DEN_FOOD_START := 5
const PREY_FOOD_CAP := 8
# A pack hunts once its larder reaches this mark, and a starving pack sends
# a second hunter out rather than waiting for the first to come home.
const PREDATOR_HUNGRY_FOOD := 6
const PREDATOR_STARVING_FOOD := 2

# Wild ecology: toggle, caps, and pacing. Existing exact-accounting suites
# run with `wild_ecology` off, same pattern as fog and the gold trickle.
var wild_ecology := true
var wild_dens_max := 16 * map_area_scale
var wild_spawn_chance := 0.55
var wild_spawn_weights := {
	"rabbit_warren": 22, "wolf_den": 17, "spider_den": 14,
	"frog_den": 15, "owlbear_den": 9,
	"kobold_den": 11, "gnome_enclave": 9, "bandit_camp": 11, "hag_coven": 9,
}
var den_migrate_ticks := 300
var prey_regrow_ticks := 30
# Hunger pressure: packs burn their larder faster and go hunting sooner, so
# a full map of wildlife keeps moving, eating, and pushing at the farms.
var predator_upkeep_ticks := 90
var wild_den_rest := 110
var dens_migrated := 0
var dens_starved := 0
var wild_dens_spawned := 0
var wild_respawn_rest_left := 0
var hunts_made := 0

# M6.2 — factions & tension. All knobs are vars so tests can compress time.
var tension := {} # "a|b" -> -3..3, drifting toward 0
var tension_decay_ticks := 500
var claim_friction_ticks := 120
var _claim_left := 120
var den_claim_radius := 6
var claims_felt := 0
var feud_ticks := 200
var _feud_left := 200
var feuds_triggered := 0
var kobold_theft_ticks := 150
var kobold_thefts := 0
var gnome_trade_ticks := 200
var gnome_trade_gold := 1
var gnome_trades := 0
var bandit_muster_ticks := 300
var bandit_hp := 5
var bandit_take := 10 # the most one mug lifts from a purse
var bandit_reach := 24 # how far from camp bandits look for purses
var bandit_mugs := 0
var bandits_spawned := 0
var hag_curse_ticks := 300
var hag_curse_duration := 300
var hag_reach := 20
var curses_cast := 0

# M6.3 — terrain actions & the druid's reaction.
var drain_cost := DRAIN_COST
var clear_cost := CLEAR_COST
# tile -> {"kind": "drain"|"clear", "progress": int}; cleared on completion.
var terrain_works := {}
var tiles_drained := 0
var tiles_cleared := 0
var pollution := 0 # wilds despoiled: forests felled and marshes drained
var druid_pollution_limit := 8
var wilderness_tended := 0
var druids_departed := 0

# M4 — heroes. Attraction pace and hero count are vars so tests and tuning
# can adjust them. Bounties are the player's one-tap flags on dens; loot
# piles are what fallen heroes (and cleared dens) leave behind.
var heroes_enabled := true
var hero_attraction_ticks := 45 # a roll every ~45s of normal time
var _hero_attraction_left := 45
var hero_arrival_chance := 0.75
# Finishing a hall of any kind pulls the next attraction roll forward to
# this — the first hero steps out within seconds of the door opening.
var hero_first_arrival_ticks := 10
# The realm's hero ceiling follows its living peasant population: one hero
# per five souls, always at least one. Lose people (or grow too fast) and
# the hall can find itself over its means.
var hero_cap_per_peasant := 5
var hero_cap_min := 1
var hero_over_cap_warnings := 2
var hero_over_cap_warning_gap := 30
# After a hunt or a tavern evening, leisure is off the books for this
# long — heroes rotate between pastimes and the wilds instead of
# grinding one warren (or one dice table) until it runs dry.
var hero_leisure_cooldown := 60
# A short breath between ventures, so heroes don't bounce from one activity
# straight into the next without pause.
var hero_idle_min := 2
var hero_idle_max := 6
# After charting a frontier tile, a scout may press on rather than switch.
var hero_explore_continue_chance := 0.7
# Aggro: an enemy in this radius pulls a hero off whatever they were doing
# and into a fight. Foes caught tearing at a building raise the alarm much
# farther out. Only overriding needs (fleeing, exhaustion, being indoors)
# keep a hero from answering.
var hero_aggro_radius := 6
var hero_alarm_radius := 12
# Speculative hero searches stop at this depth; real travel routes are not
# capped, but picking a fight or a frontier never needs a whole-map flood.
var hero_search_radius := 10
# Rangers read the land farther out than most, so a charted pocket never
# strands them without a frontier to roam toward.
var ranger_search_radius := 40
var heroes_spawned := 0
var heroes_fallen := 0
var heroes_departed := 0
# Recently departed or deceased heroes, newest first: class, level, tick and
# cause, so the roster can remember them after they are gone from the map.
var hero_history: Array = []
var hero_history_max := 20
var _hero_over_cap_warnings_left := 2
var _hero_over_cap_warn_in := 0
var dens_cleared_by_heroes := 0
var market_sales := 0
var taverns := 0
var markets := 0
var shrines := 0
# M7.1 — hall production totals (per-building stocks live on the building
# dict so each hall can be inspected on its own).
var gear_forged := 0
var gear_sales := 0
var mana_channeled := 0
var mead_brewed := 0
var herbs_grown := 0
var curses_cured := 0
var ranger_calm_radius := 8
# M7.3 — graveyard, sewer and tribute tuning. Vars so tests can compress
# risk cycles and pin down exact costs without waiting a whole session.
var graveyards := 0
var sewers := 0
var graveyard_reach := 18
var graveyard_risk_ticks := 45
var graveyard_risk_chance := 0.65
var grave_corpse_cap := 9
var undead_loyalty_ticks := 160
var undead_army_cap := 3
var shrine_ward_radius := 8
var corpses_buried := 0
var undead_risen := 0
var undead_raised := 0
var undead_lost := 0
var undead_destroyed := 0
var undead_warded := 0

var sewer_rat_ticks := 120
var sewer_rats_per_building := 2
var rat_spoil := 2
var rats_spawned := 0
var rats_destroyed := 0
var food_spoiled := 0
var plague_check_ticks := 60
var plague_chance := 0.25
var plague_overcrowd_chance := 0.05
var plague_safe_base := 6
var plague_sewer_capacity := 4
var plague_graveyard_capacity := 2
var _plague_left := 60
var plague_outbreaks := 0

var tribute_cost := TRIBUTE_COST
var tribute_ticks := TRIBUTE_TICKS
var tribute_paid := 0

var bounties := {} # den tile -> {reward}
var bounties_posted := 0
var bounties_paid := 0
var explore_bounties := {} # uncharted tile -> {reward}
var explore_bounties_posted := 0
var explore_bounties_paid := 0
var loot_piles := {} # tile -> gold

# M5 — fog state: one layer. `explored` is the map you have charted, and
# charted ground stays lit for good. Open-ground accounting lets the
# exploration flood skip the "there is no frontier anywhere" case in O(1)
# instead of flooding the whole charted map per hero decision.
var fog_enabled := true
var explored := PackedByteArray() # 0 unseen, 1 revealed (permanent)
var open_tiles := PackedByteArray() # 1 for grass/forest tiles
var open_tile_total := 0
var open_tiles_explored := 0
var uncharted_open := {} # open tiles no one has charted yet
var tiles_explored := 0
var landmarks_spotted := 0
# Bumped whenever the explored layer changes, so the view can refresh its fog
# texture in O(1) instead of rescanning every tile each frame.
var fog_version := 0

# Provisions capacity of the realm: complete farms feed people.
func fed_capacity() -> int:
	return farms * farm_capacity_pop

func hero_cap() -> int:
	# A realm of five peasants can keep one hero; larger populations support
	# proportionally more, but never fewer than one.
	var ratio := maxi(1, hero_cap_per_peasant)
	return maxi(hero_cap_min, floori(float(pop) / float(ratio)))

func attach_world(w) -> void:
	world = w
	rng.seed = 777
	# Settings may have resized the world before attach (pre-game): derived
	# lair counts follow the actual world scale, and the starting purse and
	# population come from the start_* overrides (defaults = code consts).
	gold = start_gold
	pop = start_pop
	pop_cap = start_pop
	map_area_scale = pow(float(w.map_scale), lair_density_exponent)
	den_seed_count = 3.0 * map_area_scale
	dens_max = 5.0 * map_area_scale
	wild_dens_max = 16.0 * map_area_scale
	_hero_attraction_left = hero_attraction_ticks
	_claim_left = claim_friction_ticks
	_feud_left = feud_ticks
	_plague_left = plague_check_ticks
	keep_pos = Vector2i(int(w.size_x / 2.0), int(w.size_y / 2.0))
	buildings[keep_pos] = {"kind": "castle", "complete": true, "tax": 0,
		"hp": building_max_hp("castle"), "max_hp": building_max_hp("castle")}
	explored.resize(w.size_x * w.size_y)
	open_tiles.resize(w.size_x * w.size_y)
	for i in w.size_x * w.size_y:
		var t: int = w.tiles[i]
		if t == w.GRASS or t == w.FOREST:
			open_tiles[i] = 1
			open_tile_total += 1
			uncharted_open[Vector2i(i % w.size_x, i / w.size_x)] = true
	if fog_enabled:
		_stamp_explored(keep_pos, keep_reveal)
	else:
		_reveal_everything()
	if seed_starting_buildings:
		_seed_starting_buildings()
	_sync_peasants()
	_hero_over_cap_warnings_left = hero_over_cap_warnings
	_hero_over_cap_warn_in = 0
	_init_tension()
	if challenge.is_empty():
		_spawn_dens()
		if wild_ecology:
			_seed_wild_dens()
	else:
		var dice := RandomNumberGenerator.new()
		dice.seed = challenge.seed
		var bans := build_costs.keys()
		for kind in RollC.PROTECTED_BUILDINGS:
			bans.erase(kind)
		for i in dice.randi_range(2, 4):
			challenge.bans.append(RollC.draw(bans, dice))
		_seed_challenge_dens(dice)
		challenge.goal = RollC.choose_goal(self, dice)

func challenge_settings() -> Dictionary:
	return {} if challenge.is_empty() else RollC.SETTING_OVERRIDES

func building_banned(kind: String) -> bool:
	return not challenge.is_empty() and challenge.bans.has(kind)

func _challenge_progress(goal_type: String, amount: int, kind := "") -> void:
	if challenge.is_empty() or challenge.won:
		return
	var goal: Dictionary = challenge.goal
	if goal.get("type") != goal_type or goal.get("kind", "") != kind:
		return
	challenge.progress = mini(goal.target, challenge.progress + amount)
	if challenge.progress >= goal.target:
		challenge.won = true
		last_event = "Roll the Bones: objective complete!"

func _credit_gold(amount: int) -> void:
	gold += amount
	_challenge_progress("gold", amount)

func set_fog_enabled(on: bool) -> void:
	# Dev/tuning toggle. Turning fog back on re-charts from where the realm
	# actually stands now: the keep's ground and every friendly agent.
	if fog_enabled == on:
		return
	fog_enabled = on
	fog_version += 1
	for a in agents:
		a.fog_tile = Vector2i(-1, -1)
	if on:
		explored.fill(0)
		tiles_explored = 0
		open_tiles_explored = 0
		uncharted_open.clear()
		for i in open_tiles.size():
			if open_tiles[i] == 1:
				uncharted_open[Vector2i(i % world.size_x, i / world.size_x)] = true
		landmarks_spotted = 0
		_stamp_explored(keep_pos, keep_reveal)
		_fog_tick()
	else:
		_reveal_everything()

func _reveal_everything() -> void:
	explored.fill(1)
	tiles_explored = explored.size()
	open_tiles_explored = open_tile_total
	uncharted_open.clear()
	fog_version += 1

func _reveal_radius(a) -> float:
	if not a.kingdom_owned:
		return 0.0
	return hero_reveal if a.kind == "hero" else worker_reveal

func _stamp_explored(p: Vector2i, radius: float) -> void:
	# Chart a disc of tiles around `p`; newly charted dens are landmarks.
	var r := int(ceili(radius))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if Vector2(dx, dy).length() > radius:
				continue
			var q := p + Vector2i(dx, dy)
			if not world.in_bounds(q):
				continue
			var i: int = q.y * world.size_x + q.x
			if explored[i] == 1:
				continue
			explored[i] = 1
			fog_version += 1
			tiles_explored += 1
			if open_tiles[i] == 1:
				open_tiles_explored += 1
				uncharted_open.erase(q)
			if dens.has(q):
				landmarks_spotted += 1
				var kind_key: String = dens[q].get("kind", "goblin_den")
				last_event = DEN_KINDS[kind_key].spies_as

func _fog_tick() -> void:
	if not fog_enabled:
		return
	for a in agents:
		# Dismissed heroes and the reaped are no longer the realm's eyes.
		if not a.kingdom_owned or _removals.has(a):
			continue
		# Only the realm's folk chart the map. Goblins, bandits and wild
		# creatures reveal nothing — the wild keeps its secrets.
		if a.kind == "goblin" or a.kind == "creature" or a.kind == "bandit" \
				or a.kind == "rat" or a.kind == "undead":
			continue
		var t: Vector2i = a.tile()
		if t != a.fog_tile:
			a.fog_tile = t
			_stamp_explored(t, _reveal_radius(a))

func explored_at(p: Vector2i) -> bool:
	if not fog_enabled:
		return true
	return world.in_bounds(p) and explored[p.y * world.size_x + p.x] == 1

func find_path(from: Vector2i, to: Vector2i, max_depth := -1) -> Array:
	return world.find_path(from, to, max_depth)

func _friendly_to_enter(a) -> bool:
	if _removals.has(a):
		return false
	return a.kind == "peasant" or a.kind == "collector" or a.kind == "guard" \
		or (a.kind == "hero" and a.kingdom_owned)

func near_building(a, origin: Vector2i, margin := 2) -> bool:
	if a.inside == origin:
		return true
	if not buildings.has(origin):
		return false
	var kind := String(buildings[origin].get("kind", ""))
	return building_rect(origin, kind).grow(margin).has_point(a.tile())

func at_assigned_target(a, dest: Vector2i, purpose: String) -> bool:
	# A failed path looks like an empty path, which must not count as arrival
	# or a worker could enter or repair a structure from across the map.
	if not ARRIVAL_PURPOSES.has(purpose):
		return true
	var origin := building_origin_at(dest)
	if origin.x >= 0:
		return near_building(a, origin)
	return a.tile() == dest or a.adjacent_to(dest)

func can_enter_on_arrival(a, state: String, purpose: String) -> bool:
	if not unit_collision or not _friendly_to_enter(a):
		return false
	if state == AgentC.FLEEING or state == AgentC.RETURNING:
		return true
	if state != AgentC.TO_TARGET:
		return false
	return purpose == AgentC.FARM or purpose == AgentC.COLLECT \
		or purpose == AgentC.RECRUIT or purpose == AgentC.SHOP \
		or purpose == AgentC.GEAR or purpose == AgentC.REST \
		or purpose == AgentC.PRAY or purpose == AgentC.CAROUSE

func enter_building(a, origin: Vector2i) -> bool:
	if not unit_collision or not buildings.has(origin) \
			or not _friendly_to_enter(a):
		return false
	a.inside = origin
	a.pos = Vector2(origin) + Vector2(0.5, 0.5)
	a.enter_pending = Vector2i(-1, -1)
	a.exit_pending = Vector2i(-1, -1)
	a.exit_wait = false
	a.inside_acted = false
	a.snap_visual = true
	a.path = []
	a.move_dest = origin
	return true

func leave_building(a, toward := Vector2i(-1, -1)) -> bool:
	if a.inside.x < 0:
		return false
	var origin: Vector2i = a.inside
	var rect := Rect2i(origin, Vector2i.ONE)
	if buildings.has(origin):
		rect = building_rect(origin, String(buildings[origin].get("kind", "")))
	var target: Vector2i = toward if toward.x >= 0 else origin
	var t := _free_tile_around_rect(rect, target, a)
	a.inside = Vector2i(-1, -1)
	a.enter_pending = Vector2i(-1, -1)
	a.exit_pending = Vector2i(-1, -1)
	a.exit_wait = false
	a.inside_acted = false
	if t.x < 0:
		t = _free_tile_near(origin, a, 32)
	if t.x < 0:
		t = origin
	a.pos = Vector2(t) + Vector2(0.5, 0.5)
	a.snap_visual = true
	a.path = []
	return true

func agents_inside(origin: Vector2i) -> Array:
	var out := []
	for a in agents:
		if a.inside == origin and not _removals.has(a):
			out.append(a)
	return out

func tile_occupied(p: Vector2i, exclude = null) -> bool:
	for a in agents:
		if a == exclude or a.inside.x >= 0 or a.hp <= 0 or _removals.has(a):
			continue
		if a.tile() == p:
			return true
	return false

func _blocked_tiles(exclude = null, include_units := true) -> Dictionary:
	var out := {}
	if not unit_collision:
		return out
	_ensure_building_index()
	for t in _building_tile_index:
		out[t] = true
	if include_units:
		for a in agents:
			if a == exclude or a.inside.x >= 0 or a.hp <= 0 \
					or _removals.has(a):
				continue
			out[a.tile()] = true
	return out

func _free_tile_near(center: Vector2i, exclude = null, max_r := 12) -> Vector2i:
	for r in range(max_r + 1):
		for y in range(center.y - r, center.y + r + 1):
			for x in range(center.x - r, center.x + r + 1):
				if absi(x - center.x) != r and absi(y - center.y) != r:
					continue
				var q := Vector2i(x, y)
				if not world.is_walkable(q):
					continue
				if building_origin_at(q).x >= 0:
					continue
				if tile_occupied(q, exclude):
					continue
				return q
	return Vector2i(-1, -1)

func free_spawn_tile(spawn: Vector2i) -> Vector2i:
	if not unit_collision:
		return spawn
	var origin := building_origin_at(spawn)
	if origin.x >= 0:
		var kind := String(buildings[origin].get("kind", ""))
		var t := _free_tile_around_rect(building_rect(origin, kind), spawn,
			null, 1)
		if t.x >= 0:
			return t
	var t := _free_tile_near(spawn, null, 16)
	return t if t.x >= 0 else spawn

func _free_tile_around_rect(rect: Rect2i, toward: Vector2i, exclude = null,
		max_ring := 6) -> Vector2i:
	var candidates := []
	for ring in range(1, max_ring + 1):
		for y in range(rect.position.y - ring,
				rect.position.y + rect.size.y + ring):
			for x in range(rect.position.x - ring,
					rect.position.x + rect.size.x + ring):
				if x > rect.position.x - ring \
						and x < rect.position.x + rect.size.x + ring - 1 \
						and y > rect.position.y - ring \
						and y < rect.position.y + rect.size.y + ring - 1:
					continue
				var q := Vector2i(x, y)
				if not world.is_walkable(q) or building_origin_at(q).x >= 0 \
						or tile_occupied(q, exclude):
					continue
				candidates.append(q)
		if not candidates.is_empty():
			var edge := []
			for q in candidates:
				var in_x: bool = q.x >= rect.position.x and q.x < rect.end.x
				var in_y: bool = q.y >= rect.position.y and q.y < rect.end.y
				if (in_x and (q.y == rect.position.y - 1 or q.y == rect.end.y)) \
						or (in_y and (q.x == rect.position.x - 1 \
							or q.x == rect.end.x)):
					edge.append(q)
			if not edge.is_empty():
				candidates = edge
			break
	if candidates.is_empty():
		return Vector2i(-1, -1)
	candidates.sort_custom(func(a, b):
		var da := Vector2(a).distance_squared_to(Vector2(toward))
		var db := Vector2(b).distance_squared_to(Vector2(toward))
		if da != db:
			return da < db
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y)
	return candidates[0]

func _approach_tile(origin: Vector2i, from: Vector2i, exclude = null) -> Vector2i:
	var kind := String(buildings.get(origin, {}).get("kind", ""))
	if kind == "":
		return origin
	return _free_tile_around_rect(building_rect(origin, kind), from, exclude)

func path_for(a, dest: Vector2i, max_depth := -1) -> Array:
	if not unit_collision:
		a.move_dest = dest
		return world.find_path(a.tile(), dest, max_depth, {})
	if a.inside.x >= 0:
		if dest == a.inside:
			a.move_dest = dest
			return []
		if a.exit_pending != dest:
			a.exit_pending = dest
			a.exit_wait = not a.updating and not a.inside_acted
		a.move_dest = dest
		return []
	var from: Vector2i = a.tile()
	a.move_dest = dest
	var goal := dest
	var origin := building_origin_at(dest)
	if origin.x >= 0:
		goal = _approach_tile(origin, from, a)
	elif tile_occupied(dest, a):
		var free := _free_tile_near(dest, a, 3)
		if free.x >= 0:
			goal = free
	if goal.x < 0:
		return []
	return world.find_path(from, goal, max_depth, _blocked_tiles(a))

func repath_agent(a) -> bool:
	var dest: Vector2i = a.move_dest if a.move_dest.x >= 0 else a.target
	var p: Array = path_for(a, dest)
	if p.is_empty():
		return false
	a.path = p
	return true

func _eject_occupants(origin: Vector2i, rect: Rect2i) -> void:
	for a in agents:
		if a.inside != origin or _removals.has(a):
			continue
		var t := _free_tile_around_rect(rect, origin, a)
		if t.x < 0:
			t = _free_tile_near(origin, a, 32)
		if t.x < 0:
			t = origin
		a.inside = Vector2i(-1, -1)
		a.enter_pending = Vector2i(-1, -1)
		a.exit_pending = Vector2i(-1, -1)
		a.exit_wait = false
		a.inside_acted = false
		a.pos = Vector2(t) + Vector2(0.5, 0.5)
		a.snap_visual = true
		a.path = []
		a.target = Vector2i(-1, -1)
		a.move_dest = Vector2i(-1, -1)
		a.target_agent = null
		a.purpose = ""
		a.state = AgentC.IDLE
		a.fighting = false

func building_max_hp(kind: String) -> int:
	return int(building_health.get(kind, 10))

func build_cost(kind: String) -> int:
	# Live counterpart of the BUILD_COSTS const table: reads the override
	# dict so pre-game/live cost tweaks charge the configured price.
	return int(build_costs.get(kind, 0))

func has_build_kind(kind: String) -> bool:
	return build_costs.has(kind)

func building_size(kind: String) -> Vector2i:
	if not building_footprints:
		return Vector2i.ONE
	return building_sizes.get(kind, Vector2i.ONE)

func building_rect(origin: Vector2i, kind: String) -> Rect2i:
	# The keep is anchored by its centre (keep_pos); constructed buildings use
	# the tapped tile as their top-left corner.
	var offset := Vector2i.ZERO
	if building_footprints and kind == "castle":
		var sz := building_size(kind)
		offset = -Vector2i((sz.x - 1) / 2, (sz.y - 1) / 2)
	return Rect2i(origin + offset, building_size(kind))

func building_tiles(origin: Vector2i, kind: String) -> Array:
	var rect := building_rect(origin, kind)
	var out := []
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			out.append(Vector2i(x, y))
	return out

func _ensure_building_index() -> void:
	if _building_index_count == buildings.size() \
			and _building_index_footprints == building_footprints:
		return
	_building_index_count = buildings.size()
	_building_index_footprints = building_footprints
	_building_tile_index.clear()
	for origin in buildings:
		var kind: String = buildings[origin].get("kind", "")
		for t in building_tiles(origin, kind):
			_building_tile_index[t] = origin

func building_origin_at(p: Vector2i) -> Vector2i:
	_ensure_building_index()
	return _building_tile_index.get(p, Vector2i(-1, -1))

func _terrain_allows(kind: String, t: int) -> bool:
	if t == world.GRASS:
		return true
	# The grove and ranger hut are tended wild land: they can root in marsh
	# or woods as readily as on open grass.
	if kind == "herbalist_grove" or kind == "ranger_hut":
		return t == world.FOREST or t == world.SWAMP
	return false

func _building_padding_blocked(origin: Vector2i, kind: String) -> bool:
	if not building_padding:
		return false
	var rect := building_rect(origin, kind)
	var pad := BUILDING_PADDING
	for y in range(rect.position.y - pad, rect.position.y + rect.size.y + pad):
		for x in range(rect.position.x - pad, rect.position.x + rect.size.x + pad):
			var q := Vector2i(x, y)
			if rect.has_point(q):
				continue
			if building_origin_at(q).x >= 0:
				return true
	return false

func build_block_reason(p: Vector2i, kind := "") -> String:
	if building_banned(kind):
		return "Forbidden in this Roll the Bones realm"
	if world == null:
		return "Cannot build there"
	var rect := building_rect(p, kind)
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			var q := Vector2i(x, y)
			if not world.in_bounds(q):
				return "Cannot build there"
			# You cannot raise walls on land no one has charted.
			if not explored_at(q):
				return "That land is unexplored"
			# Wild dens are occupied ground: no raising walls over a warren.
			if dens.has(q):
				return "Wild beasts den there"
			if building_origin_at(q).x >= 0:
				return "Something already stands there"
			if terrain_works.has(q):
				return "Work is already underway there"
			if not _terrain_allows(kind, world.get_terrain(q)):
				return "Cannot build there"
	# Keep open ground between buildings, so settlements breathe and every
	# structure keeps its own patch of land.
	if _building_padding_blocked(p, kind):
		return "Leave a two-tile gap between buildings"
	return ""

func can_build_at(p: Vector2i, kind := "") -> bool:
	return build_block_reason(p, kind) == ""

func build_at(kind: String, p: Vector2i) -> bool:
	if not build_costs.has(kind):
		last_event = "Unknown building"
		return false
	var reason := build_block_reason(p, kind)
	if reason != "":
		last_event = reason
		return false
	var cost: int = build_costs[kind]
	if gold < cost:
		last_event = "Not enough gold"
		return false
	gold -= cost
	buildings[p] = {"kind": kind, "complete": false, "tax": 0, "progress": 0,
		"hp": building_max_hp(kind), "max_hp": building_max_hp(kind)}
	last_event = "Construction started: " + kind
	return true

func can_drain_swamp(p: Vector2i) -> bool:
	return world != null and world.in_bounds(p) and explored_at(p) \
		and world.get_terrain(p) == world.SWAMP \
		and not dens.has(p) and building_origin_at(p).x < 0 \
		and not terrain_works.has(p)

func drain_swamp(p: Vector2i) -> bool:
	# Orders the work: the fee is paid now, the land changes once labour is
	# invested (see tick_terrain). Keeps terrain shaping a real commitment,
	# like raising a building.
	if not can_drain_swamp(p):
		last_event = "Only charted, open marsh can be drained"
		return false
	if gold < drain_cost:
		last_event = "Not enough gold to drain the marsh"
		return false
	gold -= drain_cost
	terrain_works[p] = {"kind": "drain", "progress": 0}
	last_event = "Peasants begin draining the marsh"
	return true

func can_clear_forest(p: Vector2i) -> bool:
	return world != null and world.in_bounds(p) and explored_at(p) \
		and world.get_terrain(p) == world.FOREST \
		and not dens.has(p) and building_origin_at(p).x < 0 \
		and not terrain_works.has(p)

func clear_forest(p: Vector2i) -> bool:
	# Orders the work, as with draining: fee first, labour later.
	if not can_clear_forest(p):
		last_event = "Only charted, open woods can be cleared"
		return false
	if gold < clear_cost:
		last_event = "Not enough gold to clear the woods"
		return false
	gold -= clear_cost
	terrain_works[p] = {"kind": "clear", "progress": 0}
	last_event = "Peasants begin clearing the woods"
	return true

func tick_terrain(p: Vector2i) -> bool:
	# One labour tick on a terrain worksite. Returns true on the tick the
	# land changes; progress persists across workers like a build site.
	if not terrain_works.has(p):
		return false
	var w: Dictionary = terrain_works[p]
	w.progress = int(w.progress) + 1
	if int(w.progress) < terrain_work_ticks:
		return false
	terrain_works.erase(p)
	if w.kind == "drain":
		world.set_terrain(p, world.GRASS)
		_note_terrain_opened(p)
		tiles_drained += 1
		pollution += 2
		last_event = "The marsh is drained for farmland"
	else:
		world.set_terrain(p, world.GRASS)
		tiles_cleared += 1
		pollution += 1
		last_event = "The woods are cleared for timber"
	return true

func _note_terrain_opened(p: Vector2i) -> void:
	# Draining marsh creates new open ground. Track it the same way the
	# fog layer does at world attach, so exploration and build gating stay
	# consistent.
	if open_tiles.size() != world.size_x * world.size_y:
		return
	var i: int = p.y * world.size_x + p.x
	if open_tiles[i] == 1:
		return
	open_tiles[i] = 1
	open_tile_total += 1
	if explored.size() == open_tiles.size():
		if explored[i] == 1:
			open_tiles_explored += 1
		else:
			uncharted_open[p] = true

func tick_build(p: Vector2i) -> bool:
	# One work tick on a construction site; progress persists across builders.
	var b: Dictionary = buildings[p]
	b.progress = int(b.get("progress", 0)) + 1
	if b.progress >= build_work_ticks:
		complete_building(p)
		return true
	return false

func tick_repair(p: Vector2i) -> bool:
	# One repair tick on a damaged structure. Peasants restore a little health
	# at a time; progress persists across workers. Returns true when the
	# building is whole again (or no longer exists as a finished structure).
	if not buildings.has(p):
		return true
	var b: Dictionary = buildings[p]
	if not b.complete:
		return true
	var kind: String = String(b.get("kind", ""))
	var max_hp: int = int(b.get("max_hp", building_max_hp(kind)))
	var hp: int = int(b.get("hp", max_hp))
	if hp >= max_hp:
		return true
	if _hostile_near(p, repair_threat_radius):
		var hold: int = int(b.get("repair_hold", 0)) + 1
		if hold < repair_threat_every:
			b.repair_hold = hold
			return false
		b.repair_hold = 0
		hp = mini(max_hp, hp + repair_threat_amount)
	else:
		b.repair_hold = 0
		hp = mini(max_hp, hp + repair_amount)
	b.hp = hp
	if hp < max_hp:
		return false
	repairs_done += 1
	last_event = "The %s is repaired" % kind
	return true

func complete_building(p: Vector2i) -> void:
	var b: Dictionary = buildings[p]
	if b.complete:
		return
	b.complete = true
	b.progress = build_work_ticks
	match b.kind:
		"farm":
			farms += 1
		"house":
			houses += 1
			pop_cap += house_capacity_pop
		"guardhouse":
			for i in guards_per_guardhouse:
				_spawn_guard(p)
		"tavern":
			taverns += 1
		"market":
			markets += 1
		"shrine":
			shrines += 1
		"graveyard":
			graveyards += 1
			# The first burial is already in the ground; the grave earth
			# starts with one corpse to draw on.
			b.corpses = 1
			b.risk = 0
		"sewers":
			sewers += 1
			b.rat_left = sewer_rat_ticks
	# A newly finished hero hall pulls the next attraction roll forward:
	# heroes show up within seconds of the door opening, not after a stale
	# cycle has ground its way around.
	if _is_hero_hall(b.kind) and _count_kind("hero") < hero_cap():
		_hero_attraction_left = mini(_hero_attraction_left, hero_first_arrival_ticks)
	last_event = "Finished building " + b.kind
	_challenge_progress("build", 1, b.kind)

func _is_hero_hall(kind: String) -> bool:
	for cls in hero_classes:
		if _class_attracted_to(cls, kind):
			return true
	return false

func _class_attracted_to(cls: String, kind: String) -> bool:
	# M7.1: a hall can draw more than one class (the blacksmith signs
	# warriors as well as dwarves), so a row may list its halls.
	var want = hero_classes[cls].attracted_by
	if want is Array:
		return want.has(kind)
	return want == kind

func take_tax(p: Vector2i) -> int:
	var t: int = buildings[p].tax
	buildings[p].tax = 0
	tax_collected += t
	return t

func update() -> void:
	tick += 1
	_keep_trickle_tick()
	if collector == null and houses > 0:
		_spawn_collector()
	_accrue_tax()
	_halls_tick()
	_risk_buildings_tick()
	_plague_tick()
	_assign_jobs()
	_route_collector()
	if raids_enabled:
		_dens_tick()
		_assign_guards()
	if wild_ecology:
		_wild_dens_tick()
		_wild_creatures_tick()
		_factions_tick()
	if heroes_enabled:
		_attraction_tick()
		_hero_cap_tick()
		_hero_aggro_tick()
		_assign_heroes()
	for a in agents:
		a.update()
	_fog_tick()
	# Combat is adjacency-driven; with no foes around it is a cheap no-op,
	# so it runs regardless of the raid toggle (hero tests rely on it).
	_combat_step()
	_reap()
	_guard_respawn()
	# Growth from delivered labor, when the larder can support another mouth.
	if pop < pop_cap and pop < fed_capacity() \
			and food_delivered - growth_mark >= growth_food:
		pop += 1
		growth_mark = food_delivered
		last_event = "A villager arrived"
	# Shortage is soft: the realm slowly sheds people it cannot feed,
	# but never below one soul and never to game over.
	elif pop > fed_capacity() and pop > 1 \
			and tick - shortage_mark >= shortage_grace:
		pop -= 1
		shortage_mark = tick
		last_event = "The larder is bare; someone left"
	_sync_peasants()

func _keep_trickle_tick() -> void:
	# A soft floor under the economy: even a broke realm earns pocket coin.
	if tick % int(keep_trickle_ticks) == 0:
		_credit_gold(keep_trickle)

func deliver(a) -> void:
	match a.kind:
		"peasant":
			if a.carrying > 0:
				food_delivered += a.carrying
				_challenge_progress("food", a.carrying)
				deliveries += 1
				a.carrying = 0
		"goblin", "creature", "bandit":
			# Foraged roots, grazed browse, hunted prey and lifted purses all
			# end up in the home den's stores.
			if a.carrying > 0:
				var den: Dictionary = dens.get(a.home, {})
				if not den.is_empty():
					if a.loot_kind == "gold":
						den.gold = int(den.gold) + a.carrying
					else:
						den.food = int(den.food) + a.carrying
				a.carrying = 0
				a.loot_kind = ""
		_:
			if a.pouch > 0:
				var amount: int = a.pouch
				tax_deposited += amount
				a.pouch = 0
				last_event = "The collector delivered %d gold" % amount
				_credit_gold(amount)

func _spawn_peasant() -> void:
	var a = AgentC.new()
	a.setup(self, "peasant", keep_pos)
	a.home = keep_pos
	a.speed = 1.0
	agents.append(a)
func _peasant_count() -> int:
	var n := 0
	for a in agents:
		if a.kind == "peasant":
			n += 1
	return n

func _seed_starting_buildings() -> void:
	# Give the realm a small head start: one farm and one house, placed
	# on open ground within a short walk of the keep.
	for kind in ["farm", "house"]:
		var placed := false
		for r in range(1, 11):
			for x in range(-r, r + 1):
				for y in range(-r, r + 1):
					if abs(x) + abs(y) != r:
						continue
					var p: Vector2i = keep_pos + Vector2i(x, y)
					if not can_build_at(p, kind):
						continue
					buildings[p] = {"kind": kind, "complete": true, "tax": 0,
						"progress": build_work_ticks,
						"hp": building_max_hp(kind), "max_hp": building_max_hp(kind)}
					if kind == "farm":
						farms += 1
					else:
						houses += 1
						pop_cap += house_capacity_pop
					placed = true
					break
				if placed:
					break
			if placed:
				break

func _sync_peasants() -> void:
	# Population keeps growing as an abstract number; only a small visible
	# workforce ever walks the map. This keeps houses cheap to add without
	# turning the simulation into a crowd of pathfinding villagers.
	# The realm always keeps at least one pair of hands: an empty larder or a
	# warband camped on the keep must not leave the capital with nobody to
	# bring in food or mend its walls.
	var want: int = maxi(1, mini(pop, peasant_agent_cap))
	var have := _peasant_count()
	while have < want:
		if have > 0 and _hostile_near(keep_pos, peasant_spawn_threat_radius):
			break
		_spawn_peasant()
		have += 1
	while have > want:
		_remove_peasant()
		have -= 1

func _spawn_collector() -> void:
	collector = AgentC.new()
	collector.setup(self, "collector", keep_pos)
	collector.speed = 1.0
	agents.append(collector)
	last_event = "A tax collector now serves the keep"

func _remove_peasant() -> void:
	# Cull order keeps the economy alive: idlers and walkers first, working
	# builders last, laden carriers only when nothing else remains.
	var victim = _pick_victim(AgentC.IDLE, true)
	if victim == null:
		victim = _pick_victim(AgentC.TO_TARGET, true)
	if victim == null:
		victim = _pick_victim(AgentC.RETURNING, true)
	if victim == null:
		victim = _pick_victim(AgentC.FLEEING, true)
	if victim == null:
		victim = _pick_victim(AgentC.RETURNING, false)
	if victim == null:
		victim = _pick_victim(AgentC.ACTING, false)
	if victim != null:
		agents.erase(victim)

func _pick_victim(state_filter: String, only_unladen: bool):
	for a in agents:
		if a.kind == "peasant" and a.state == state_filter \
				and (not only_unladen or a.carrying == 0):
			return a
	return null

func _halls_tick() -> void:
	# M7.1 — the halls' own produce. Each building carries its own timer so
	# a late hall starts its cycle when it opens, not on a global beat.
	for p in buildings.keys():
		var b: Dictionary = buildings[p]
		if not b.complete:
			continue
		match b.kind:
			"blacksmith":
				_blacksmith_tick(b)
			"wizard_tower":
				_wizard_tower_tick(p, b)
			"ranger_hut":
				_ranger_hut_tick(p, b)
			"mead_hall":
				_mead_hall_tick(b)
			"herbalist_grove":
				_herbalist_grove_tick(p, b)

func _blacksmith_tick(b: Dictionary) -> void:
	b.forge = int(b.get("forge", 0)) + 1
	if int(b.forge) < gear_forge_ticks:
		return
	b.forge = 0
	if int(b.get("gear", 0)) >= gear_stock_cap:
		return
	b.gear = int(b.get("gear", 0)) + 1
	gear_forged += 1

func _wizard_tower_tick(p: Vector2i, b: Dictionary) -> void:
	b.channel = int(b.get("channel", 0)) + 1
	if int(b.channel) >= mana_trickle_ticks:
		b.channel = 0
		if int(b.get("mana", 0)) < mana_stock_cap:
			b.mana = int(b.get("mana", 0)) + 1
			mana_channeled += 1
	b.scry = int(b.get("scry", 0)) + 1
	if int(b.scry) >= tower_scry_ticks:
		b.scry = 0
		_stamp_explored(p, tower_reveal)

func _ranger_hut_tick(p: Vector2i, b: Dictionary) -> void:
	b.watch = int(b.get("watch", 0)) + 1
	if int(b.watch) < ranger_watch_ticks:
		return
	b.watch = 0
	# The ranger's watch lights the wilder ground around the hut; the trails
	# they walk are what makes the map's edges known to the realm.
	_stamp_explored(p, ranger_reveal)

func _mead_hall_tick(b: Dictionary) -> void:
	b.brew = int(b.get("brew", 0)) + 1
	if int(b.brew) < mead_brew_ticks:
		return
	b.brew = 0
	if int(b.get("morale", 0)) < mead_stock_cap:
		b.morale = int(b.get("morale", 0)) + 1
		mead_brewed += 1

func _herbalist_grove_tick(p: Vector2i, b: Dictionary) -> void:
	b.grow = int(b.get("grow", 0)) + 1
	if int(b.grow) >= herb_grow_ticks:
		b.grow = 0
		if int(b.get("herbs", 0)) < herb_stock_cap:
			b.herbs = int(b.get("herbs", 0)) + 1
			herbs_grown += 1
	b.tend = int(b.get("tend", 0)) + 1
	if int(b.tend) < herb_cure_ticks:
		return
	b.tend = 0
	if int(b.get("herbs", 0)) <= 0:
		return
	var farm := _nearest_cursed_farm(p)
	if farm.x < 0:
		return
	buildings[farm].cursed_until = 0
	b.herbs = int(b.herbs) - 1
	curses_cured += 1
	last_event = "Herbalists lift a hag's curse from the fields"

# --- M7.3: graveyard/shadow economy, sewers, and tribute ------------------

func _risk_buildings_tick() -> void:
	# The realm's double-edged halls keep their own clocks. Graveyards
	# collect the fallen and either raise servants for a necromancer or
	# let the unquiet claw free; sewers draw rats out of the filth.
	for p in buildings.keys():
		var b: Dictionary = buildings[p]
		if not b.complete:
			continue
		match b.kind:
			"graveyard":
				_graveyard_tick(p, b)
			"sewers":
				_sewer_tick(p, b)
	_undead_tick()
	_rat_tick()

func _graveyard_tick(p: Vector2i, b: Dictionary) -> void:
	b.risk = int(b.get("risk", 0)) + 1
	if int(b.risk) < graveyard_risk_ticks:
		return
	b.risk = 0
	if int(b.get("corpses", 0)) <= 0:
		return
	# A necromancer turns the grave's hoard of corpses into loyal servants;
	# without one, the same stock is a hazard.
	if _has_necromancer():
		if _count_undead("ally") >= undead_army_cap:
			return
		b.corpses = int(b.corpses) - 1
		_spawn_undead(p, false)
		undead_raised += 1
		last_event = "A necromancer raises a grave servant"
		return
	if _shrine_ward_at(p):
		undead_warded += 1
		if undead_warded == 1:
			last_event = "A shrine's ward keeps the graveyard quiet"
		return
	if rng.randf() > graveyard_risk_chance:
		return
	if _count_undead("hostile") >= undead_army_cap:
		return
	b.corpses = int(b.corpses) - 1
	_spawn_undead(p, true)
	undead_risen += 1
	last_event = "Unquiet dead claw free of the graveyard!"

func _has_necromancer() -> bool:
	for a in agents:
		if a.kind == "hero" and a.kingdom_owned \
				and a.hero_class == "necromancer" and not _removals.has(a):
			return true
	return false

func _count_undead(side: String) -> int:
	var n := 0
	for a in agents:
		if a.kind == "undead" and a.undead_side == side \
				and not _removals.has(a):
			n += 1
	return n

func _count_agents_home(home_pos: Vector2i, kind: String) -> int:
	var n := 0
	for a in agents:
		if a.home == home_pos and a.kind == kind and not _removals.has(a):
			n += 1
	return n

func _shrine_ward_at(p: Vector2i) -> bool:
	var r2: int = shrine_ward_radius * shrine_ward_radius
	for q in buildings:
		var b: Dictionary = buildings[q]
		if b.complete and b.kind == "shrine" \
				and Vector2(q).distance_squared_to(Vector2(p)) <= r2:
			return true
	return false

func _spawn_undead(grave: Vector2i, hostile: bool) -> void:
	var a = AgentC.new()
	a.species = "ghoul" if hostile else "skeleton"
	a.setup(self, "undead", grave)
	a.home = grave
	a.undead_side = "hostile" if hostile else "ally"
	a.speed = 1.8 if hostile else 1.7
	a.max_hp = 6 if hostile else 5
	a.hp = a.max_hp
	a.decay_left = 0 if hostile else undead_loyalty_ticks
	a.state = AgentC.IDLE
	a.purpose = ""
	agents.append(a)

func _undead_tick() -> void:
	# Hostile dead seek the living; a necromancer's servants march on the
	# realm's enemies until their loyalty runs out.
	for a in agents:
		if a.kind != "undead" or _removals.has(a):
			continue
		if a.undead_side == "ally":
			a.decay_left = int(a.decay_left) - 1
			if int(a.decay_left) <= 0:
				_removals.append(a)
				undead_lost += 1
				last_event = "The raised dead crumble back to dust"
				continue
		if a.fighting or a.state != AgentC.IDLE:
			continue
		if a.undead_side == "ally":
			var den := _nearest_den(a.tile())
			if den.x >= 0:
				a.quest_den = den
				a.assign(den_assault_tile(den, a.tile(), a), AgentC.ASSAULT)
				continue
			var foe = _nearest_foe_near(a, a.home, 18)
			if foe != null:
				a.chase(foe)
				continue
			a.assign(_wilds_spot(a.home, 4, a.tile()), AgentC.WANDER)
			a.behavior_left = 20
			continue
		var victim = _nearest_living_near(a, a.home, 18)
		if victim != null:
			a.chase(victim)
			continue
		var target := _nearest_raid_target(a.tile(), [], a.home)
		if target.x >= 0:
			a.assign(target, AgentC.RAID)
			continue
		a.assign(_wilds_spot(a.home, 4, a.tile()), AgentC.WANDER)
		a.behavior_left = 20

func _nearest_foe_near(from_agent, center: Vector2i, radius: int):
	var best = null
	var best_d := INF
	var r2 := radius * radius
	for e in agents:
		if e == from_agent or e.hp <= 0 or _removals.has(e) \
				or e.inside.x >= 0:
			continue
		if not _is_hostile_agent(e):
			continue
		var d := Vector2(e.tile()).distance_squared_to(Vector2(center))
		if d > r2 or d >= best_d:
			continue
		best_d = d
		best = e
	return best

func _nearest_living_near(from_agent, center: Vector2i, radius: int):
	var best = null
	var best_d := INF
	var r2 := radius * radius
	for e in agents:
		if e == from_agent or e.hp <= 0 or _removals.has(e) \
				or e.inside.x >= 0:
			continue
		if not e.kingdom_owned:
			continue
		if e.kind != "hero" and e.kind != "guard" and e.kind != "peasant":
			continue
		var d := Vector2(e.tile()).distance_squared_to(Vector2(center))
		if d > r2 or d >= best_d:
			continue
		best_d = d
		best = e
	return best

func _nearest_peasant_near(center: Vector2i, radius: int):
	# Monsters see the realm's workers as prey, not just its walls.
	var best = null
	var best_d := INF
	var r2 := radius * radius
	for e in agents:
		if e.kind != "peasant" or not e.kingdom_owned \
				or e.hp <= 0 or _removals.has(e):
			continue
		var d := Vector2(e.tile()).distance_squared_to(Vector2(center))
		if d > r2 or d >= best_d:
			continue
		best_d = d
		best = e
	return best

func _has_raid_target(from: Vector2i) -> bool:
	if _nearest_raid_target(from).x >= 0:
		return true
	return _nearest_peasant_near(from, peasant_sight) != null

func _hostile_near(center: Vector2i, radius: int) -> bool:
	# Used to keep peasants from repairing under the enemy's nose.
	var r2 := radius * radius
	for a in agents:
		if a.hp <= 0 or _removals.has(a) or not _is_hostile_agent(a):
			continue
		if Vector2(a.tile()).distance_squared_to(Vector2(center)) <= r2:
			return true
	return false

func _committed_to_raid(a) -> bool:
	# A goblin warband with a building mission keeps its eyes on the prize:
	# the walls are the target, not whatever workers scurry past. Prowlers,
	# raiders sent after a peasant, and other monsters still hunt workers.
	return a.kind == "goblin" and a.purpose == AgentC.RAID

func undead_raid(u) -> void:
	# The unquiet dead do not loot; they spoil what the living need. A farm
	# loses provisions, a house loses coin to broken stores and panic.
	if buildings.has(u.target) and buildings[u.target].complete:
		var b: Dictionary = buildings[u.target]
		match b.kind:
			"farm":
				var spoiled: int = mini(rat_spoil, food_delivered)
				food_delivered -= spoiled
				food_spoiled += spoiled
				last_event = "Unquiet dead spoil provisions in the fields!"
			_:
				var lost: int = mini(2, gold)
				gold -= lost
				last_event = "Unquiet dead claw at a building in the night!"

func undead_assault_tick(u) -> void:
	# The den's damage comes from the combat step's siege accounting; the
	# servant lingers while its target stands, then fades when the lair is
	# cleared or its loyalty expires.
	if not dens.has(u.quest_den):
		u.state = AgentC.IDLE
		u.purpose = ""
		return
	if not _close_on_den(u, u.quest_den):
		u.work_left = 2
		return
	u.work_left = 1

func _sewer_tick(p: Vector2i, b: Dictionary) -> void:
	b.rat_left = int(b.get("rat_left", sewer_rat_ticks)) - 1
	if int(b.rat_left) > 0:
		return
	b.rat_left = sewer_rat_ticks
	if _count_agents_home(p, "rat") >= sewer_rats_per_building:
		return
	_spawn_rat(p)

func _spawn_rat(sewer_pos: Vector2i) -> void:
	var a = AgentC.new()
	a.species = "rat"
	a.setup(self, "rat", sewer_pos)
	a.home = sewer_pos
	a.speed = 3.2
	a.max_hp = 2
	a.hp = a.max_hp
	agents.append(a)
	rats_spawned += 1

func _rat_tick() -> void:
	for a in agents:
		if a.kind != "rat" or _removals.has(a) or a.fighting:
			continue
		if a.state != AgentC.IDLE:
			continue
		if a.behavior_left > 0:
			a.behavior_left -= 1
			continue
		var farm := _nearest_complete("farm", a.tile())
		if farm.x >= 0:
			a.assign(farm, AgentC.RAID)
			a.behavior_left = 45
		else:
			a.assign(_wilds_spot(a.home, 4, a.tile()), AgentC.WANDER)
			a.behavior_left = 30

func rat_raid(a) -> void:
	# Rats do not raze; they get into the stores and spoil what they cannot
	# eat. Guards and heroes can cut them down before the damage is done.
	if buildings.has(a.target) and buildings[a.target].complete:
		var spoiled: int = mini(rat_spoil, food_delivered)
		food_delivered -= spoiled
		food_spoiled += spoiled
		last_event = "Sewer rats spoil provisions in the larder!"

func _plague_tick() -> void:
	# Crowded houses breed fever; drains and sewers keep it at bay. The
	# risk only starts once a settlement outgrows its sanitation.
	_plague_left -= 1
	if _plague_left > 0:
		return
	_plague_left = plague_check_ticks
	var chance := _plague_chance_for(pop)
	if chance <= 0.0 or rng.randf() > chance:
		return
	pop = maxi(1, pop - 1)
	shortage_mark = tick
	plague_outbreaks += 1
	last_event = "Fever spreads through the crowded houses!"

func _plague_chance_for(population: int) -> float:
	# A base outbreak chance, rising sharply for every person the realm
	# cannot safely house. Sewers and burial ground raise that safe capacity.
	var safe: int = plague_safe_base + sewers * plague_sewer_capacity \
		+ _graveyard_plague_relief()
	var over := population - safe
	if over <= 0:
		return 0.0
	return minf(1.0, plague_chance + plague_overcrowd_chance * float(over))

func _graveyard_plague_relief() -> int:
	var relief := 0
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.complete and b.kind == "graveyard":
			relief += plague_graveyard_capacity
	return relief

# --- tribute diplomacy ----------------------------------------------------

func tribute_active(p: Vector2i) -> bool:
	return dens.has(p) and int(dens[p].get("tribute_until", 0)) > tick

func can_pay_tribute(p: Vector2i) -> bool:
	if not dens.has(p):
		return false
	var kind: String = dens[p].get("kind", "")
	if kind != "bandit_camp" and kind != "gnome_enclave":
		return false
	return not tribute_active(p)

func pay_tribute(p: Vector2i) -> bool:
	if not can_pay_tribute(p):
		last_event = "There is no tribute to pay here"
		return false
	if gold < tribute_cost:
		last_event = "Not enough gold for tribute"
		return false
	gold -= tribute_cost
	var den: Dictionary = dens[p]
	den.tribute_until = tick + tribute_ticks
	tribute_paid += 1
	if den.get("kind", "") == "bandit_camp":
		den.next_muster = bandit_muster_ticks
		last_event = "Bandits take the tribute and stay their hands"
	else:
		# Gnome coin buys a truce in the hills; the kobold feud cools while
		# the tinkers' tribute keeps the claim dispute off the ledger.
		shift_tension("kobolds", "gnomes", 3)
		last_event = "Gnome tribute buys a truce in the hills"
	return true

func _gnome_tribute_active() -> bool:
	for p in dens:
		if dens[p].get("kind", "") == "gnome_enclave" and tribute_active(p):
			return true
	return false

func _gnome_warded_pair(a: String, b: String) -> bool:
	if not ((a == "kobolds" and b == "gnomes") \
			or (a == "gnomes" and b == "kobolds")):
		return false
	return _gnome_tribute_active()

func _nearest_cursed_farm(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.kind != "farm" or not b.complete or not is_cursed(p):
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _mead_morale_bonus() -> int:
	# Strong drink and louder boasts: mead heartens the realm's fighters,
	# which shows up as a pull toward bounty flags.
	var total := 0
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.complete and b.kind == "mead_hall":
			total += int(b.get("morale", 0))
	return mini(total / 3, 2)

func _ranger_calm_at(p: Vector2i) -> bool:
	# A ranger's watch keeps the wild things from ranging into the settled
	# fields nearby.
	for b in buildings:
		var row: Dictionary = buildings[b]
		if row.complete and row.kind == "ranger_hut" \
				and Vector2(b).distance_to(Vector2(p)) <= ranger_calm_radius:
			return true
	return false

func _accrue_tax() -> void:
	if tick % tax_rate_ticks != 0:
		return
	for p in buildings:
		var b: Dictionary = buildings[p]
		if not b.complete:
			continue
		var row: Dictionary = BUILD_TAX.get(b.kind, {})
		if row.is_empty():
			continue
		b.tax = mini(int(b.tax) + int(row.rate), int(row.cap))

func _assign_jobs() -> void:
	for a in agents:
		if a.kind != "peasant" or a.state != AgentC.IDLE:
			continue
		var site := _nearest_free_site(a.tile())
		if site.x >= 0 and a.assign(site, AgentC.BUILD):
			continue
		var repair := _nearest_free_repair(a.tile())
		if repair.x >= 0 and a.assign(repair, AgentC.REPAIR):
			continue
		var work := _nearest_free_terrain(a.tile())
		if work.x >= 0 and a.assign(work, AgentC.TERRAIN):
			continue
		var farm := _nearest_free_farm(a.tile())
		if farm.x >= 0:
			a.assign(farm, AgentC.FARM)

func _route_collector() -> void:
	if collector == null or collector.state != AgentC.IDLE:
		return
	var stops := []
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.complete and int(b.tax) > 0:
			stops.append(p)
	if stops.is_empty():
		return
	var here: Vector2i = collector.tile()
	stops.sort_custom(func(a, b):
		return Vector2(a).distance_squared_to(Vector2(here)) \
			< Vector2(b).distance_squared_to(Vector2(here)))
	collector.start_round(stops)

func _claimed(target: Vector2i, purpose: String) -> bool:
	for a in agents:
		if a.purpose == purpose and a.target == target \
				and (a.state == AgentC.TO_TARGET or a.state == AgentC.ACTING):
			return true
	return false

func _nearest_free_terrain(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in terrain_works:
		if _claimed(p, AgentC.TERRAIN):
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _nearest_free_site(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in buildings:
		if buildings[p].complete or _claimed(p, AgentC.BUILD):
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _nearest_free_repair(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in buildings:
		var b: Dictionary = buildings[p]
		if not b.complete or _claimed(p, AgentC.REPAIR):
			continue
		var kind: String = String(b.get("kind", ""))
		var max_hp: int = int(b.get("max_hp", building_max_hp(kind)))
		var hp: int = int(b.get("hp", max_hp))
		if hp >= max_hp:
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _farm_workers(p: Vector2i) -> int:
	var n := 0
	for a in agents:
		if a.purpose == AgentC.FARM and a.target == p \
				and a.state != AgentC.IDLE and a.state != AgentC.FLEEING:
			n += 1
	return n

func _nearest_free_farm(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.kind != "farm" or not b.complete:
			continue
		if is_cursed(p):
			continue # a cursed field yields nothing; farmers stay away
		if _farm_workers(p) >= farm_workers_per_farm:
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

# --- M3: goblins & guards --------------------------------------------------

func _roll_den_food() -> int:
	return rng.randi_range(den_start_food_min, den_start_food_max)

func _spawn_dens() -> void:
	# Dens prefer mountain shoulders whose doorstep is actually connected to
	# the realm, but they are not bound to the hills: any reachable patch of
	# wild ground will do. Preference is a chance, not a hard restriction, so
	# the realm's lairs ring every approach instead of only the mountain
	# border.
	for i in den_seed_count:
		var p := _pick_goblin_den_site()
		if p.x < 0:
			break
		_place_goblin_den(p)
	# The wilds do not refill instantly after a clearing.
	den_respawn_rest_left = den_respawn_rest

func _pick_goblin_den_site() -> Vector2i:
	# Favour the hills, then fall back to any wild ground. A broken shoulder
	# is still the most goblin-like squat, but the whole wilds are fair game.
	if rng.randf() < den_mountain_preference:
		var hill := _mountain_edge_site()
		if hill.x >= 0:
			return hill
	var wild := _wild_ground_site()
	if wild.x >= 0:
		return wild
	return _mountain_edge_site()

func _wild_ground_site(min_keep := den_wild_min,
		clearance := den_civ_clearance, attempts := 160) -> Vector2i:
	# Any reachable wild tile (grass, woods, or marsh) away from the realm,
	# clear of buildings and works, and not already a lair.
	for _i in attempts:
		var p := Vector2i(
			rng.randi_range(2, world.size_x - 3),
			rng.randi_range(2, world.size_y - 3))
		var t: int = world.get_terrain(p)
		if t != world.GRASS and t != world.FOREST and t != world.SWAMP:
			continue
		if dens.has(p) or building_origin_at(p).x >= 0 or terrain_works.has(p):
			continue
		if Vector2(p).distance_to(Vector2(keep_pos)) < min_keep:
			continue
		var near_civ := false
		for b in buildings:
			if Vector2(b).distance_to(Vector2(p)) < clearance:
				near_civ = true
				break
		if near_civ:
			continue
		if find_path(p, keep_pos).is_empty():
			continue
		return p
	return Vector2i(-1, -1)

func _place_goblin_den(p: Vector2i) -> void:
	dens[p] = {
		"kind": "goblin_den",
		"level": 1,
		"hp": den_hp,
		"max_hp": den_hp,
		"food": _roll_den_food(),
		"gold": 0,
		"intent": "lurk",
		"intent_left": 30 + rng.randi_range(0, 40),
		"next_muster": _den_muster_wait(),
	}

func _den_respawn_tick() -> void:
	if not _challenge_den_allowed("goblin_den"):
		return
	# Goblin lairs refill on their own clock; other dens (wild ecology) do
	# not crowd them out of the cap.
	if den_respawn_rest_left > 0:
		den_respawn_rest_left -= 1
		return
	if _count_goblin_dens() >= dens_max * _challenge_density():
		return
	if not _try_spawn_den():
		# No suitable lair right now: look again soon, without spinning.
		den_respawn_rest_left = 30 + rng.randi_range(0, 60)

func _count_goblin_dens() -> int:
	var n := 0
	for p in dens:
		if dens[p].get("kind", "goblin_den") == "goblin_den":
			n += 1
	return n

func _count_hostile_dens() -> int:
	var n := 0
	for p in dens:
		if is_hostile_den(p):
			n += 1
	return n

func _try_spawn_den() -> bool:
	# The wild regrows lairs from time to time, but shy of civilization:
	# a site must sit far from the keep and clear of every building. Hills
	# are the favourite cradle; wild ground is the fallback.
	if rng.randf() > den_spawn_chance:
		return false
	var pick := _pick_goblin_den_site()
	if pick.x < 0:
		return false
	_place_goblin_den(pick)
	dens_spawned += 1
	den_respawn_rest_left = den_respawn_rest + rng.randi_range(0, 180)
	last_event = "A new goblin den stirs in the wilds!"
	return true

func siege_tile_for(den: Vector2i, from: Vector2i, exclude = null) -> Vector2i:
	# A free walkable tile in the ring the siege step counts, closest to the
	# assailant. If every approach is held, there is no tile to move to yet.
	var best := Vector2i(-1, -1)
	var best_d := INF
	for d in world.DIRS_ALL:
		var n: Vector2i = den + d
		if not world.is_walkable(n) or building_origin_at(n).x >= 0 \
				or tile_occupied(n, exclude):
			continue
		var dist := Vector2(n).distance_squared_to(Vector2(from))
		if dist < best_d:
			best_d = dist
			best = n
	return best

func den_assault_tile(den: Vector2i, from: Vector2i, exclude = null) -> Vector2i:
	var t := siege_tile_for(den, from, exclude)
	return t if t.x >= 0 else den_doorstep(den, from)

func _close_on_den(a, den: Vector2i) -> bool:
	# Assailants whose first approach is blocked can end up working from a
	# free tile outside the siege ring. Keep trying to close in as the
	# defenders move rather than settling there forever.
	if a.adjacent_to(den):
		return true
	var t := siege_tile_for(den, a.tile(), a)
	if t.x < 0:
		return false
	var p: Array = path_for(a, t)
	if p.is_empty():
		return false
	a.purpose = AgentC.ASSAULT
	a.target = t
	a.move_dest = t
	a.state = AgentC.TO_TARGET
	a.path = p
	return true

func den_doorstep(den: Vector2i, from: Vector2i) -> Vector2i:
	# Agents rally on a walkable neighbour of the lair: mountain dens have no
	# walkable tile of their own, and keeping besiegers off even a wild den's
	# tile lets them ring it properly.
	var best := den
	var best_d := INF
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = den + d
		if world != null and world.in_bounds(n) \
				and world.get_terrain(n) != world.MOUNTAIN \
				and world.get_terrain(n) != world.WATER:
			var dist := Vector2(n).distance_squared_to(Vector2(from))
			if dist < best_d:
				best_d = dist
				best = n
	return best

func _dens_tick() -> void:
	# The den is the warband orchestrator: it musters goblins over time and
	# periodically imposes a weighted-random mood on whoever is home. Wild
	# dens (ecology) run their own simpler machine in `_wild_dens_tick`.
	# Index the idle goblins once so a full wilderness does not rescan every
	# agent for every den.
	var idle_by_home := {}
	var idle_goblins := []
	var goblin_count_by_home := {}
	for a in agents:
		if a.kind == "goblin":
			goblin_count_by_home[a.home] = int(goblin_count_by_home.get(a.home, 0)) + 1
		if a.kind == "goblin" and a.state == AgentC.IDLE and not a.fighting:
			if not idle_by_home.has(a.home):
				idle_by_home[a.home] = []
			idle_by_home[a.home].append(a)
			idle_goblins.append(a)
	var mustering := {}
	for p in dens:
		var den: Dictionary = dens[p]
		if den.get("kind", "goblin_den") != "goblin_den":
			continue
		if int(den.next_muster) > 0:
			den.next_muster = int(den.next_muster) - 1
		else:
			_den_muster(p, den, int(goblin_count_by_home.get(p, 0)))
		var idle: Array = idle_by_home.get(p, [])
		if den.intent == "muster":
			# Gathering a warband: hold the home goblins and watch for quorum.
			if idle.size() >= min_warband \
					and _has_raid_target(p):
				_launch_raid(p, idle)
			else:
				den.intent_left = int(den.intent_left) - 1
				if int(den.intent_left) <= 0:
					den.intent = "lurk"
					den.intent_left = 20
		elif int(den.intent_left) > 0:
			den.intent_left = int(den.intent_left) - 1
		else:
			_den_pick_mood(p, den, idle)
		if den.intent == "muster":
			mustering[p] = true
	_den_respawn_tick()
	_goblin_tick(idle_goblins, mustering)

func _den_mood_weights(den: Dictionary) -> Dictionary:
	# Hunger drives the mood: a den low on provisions gets restless — it
	# forages hard and raids for what it cannot grow.
	var hungry := int(den.food) <= DEN_HUNGRY_FOOD
	return {
		"lurk": 25,
		"prowl": 20,
		"forage": 25 if hungry else 15,
		"raid": 30 if hungry else 15,
	}

func _den_muster_wait() -> int:
	# Dens do not muster in lockstep: each wait is 1-2x the base interval.
	return den_muster_ticks + rng.randi_range(0, den_muster_ticks)

func _den_muster(p: Vector2i, den: Dictionary, pop: int) -> void:
	den.next_muster = int(den.next_muster) - 1
	if int(den.next_muster) > 0:
		return
	den.next_muster = _den_muster_wait()
	if pop >= 2 + int(den.level):
		return
	if pop == 0:
		# A lone scout always emerges, even from a starving den — the wild
		# never stays empty, and a hunted den can slowly rebuild.
		_spawn_goblin(p)
		return
	if int(den.food) < muster_food_cost:
		return # hungry den: no new goblins
	den.food = int(den.food) - muster_food_cost
	_spawn_goblin(p)

func _den_pick_mood(p: Vector2i, den: Dictionary, idle: Array) -> void:
	# A den does not send a second warband while its first is still out: hold
	# in rest until the raiders come home (peasant skirmishes can prolong a
	# march well past the usual rest window).
	if _raiders_out(p) > 0:
		den.intent = "rest"
		den.intent_left = maxi(int(den.intent_left), 20)
		return
	var weights: Dictionary = den_intent_weights \
		if not den_intent_weights.is_empty() else _den_mood_weights(den)
	var roll := _weighted_intent(weights)
	intents_seen[roll] = true
	match roll:
		"lurk":
			den.intent = "lurk"
			den.intent_left = 40 + rng.randi_range(0, 40)
		"prowl":
			den.intent = "prowl"
			den.intent_left = 30 + rng.randi_range(0, 30)
			_warband_behave(AgentC.PROWL, idle)
		"forage":
			den.intent = "forage"
			den.intent_left = 30 + rng.randi_range(0, 30)
			_warband_behave(AgentC.FORAGE, idle)
		"raid":
			if idle.size() < min_warband:
				# Too few raiders home: call them in and hold a muster until
				# the warband is ready (or the patience runs out).
				den.intent = "muster"
				den.intent_left = 30 + rng.randi_range(0, 30)
				_warband_behave(AgentC.LURK, idle)
			elif not _has_raid_target(p):
				# Nothing worth burning yet: rest a little and re-roll.
				den.intent = "lurk"
				den.intent_left = 20
			else:
				_launch_raid(p, idle)

func _weighted_intent(weights: Dictionary) -> String:
	var total := 0
	for k in weights:
		total += maxi(0, int(weights[k]))
	if total <= 0:
		return "lurk"
	var r := rng.randi_range(1, total)
	for k in weights:
		r -= maxi(0, int(weights[k]))
		if r <= 0:
			return k
	return "lurk"

func _idle_goblins_at(den_pos: Vector2i) -> Array:
	var idle := []
	for a in agents:
		if a.kind == "goblin" and a.home == den_pos and a.state == AgentC.IDLE \
				and not a.fighting:
			idle.append(a)
	return idle

func _warband_behave(mood: String, idle: Array) -> void:
	# The den's mood sweeps up every idle goblin — whether that is a raiding
	# party or a lazy afternoon depends on the roll.
	for a in idle:
		_goblin_behave(a, mood)

func _raiders_out(den_pos: Vector2i) -> int:
	var n := 0
	for a in agents:
		if a.kind == "goblin" and a.home == den_pos \
				and a.purpose == AgentC.RAID and a.hp > 0 \
				and not _removals.has(a):
			n += 1
	return n

func _launch_raid(den_pos: Vector2i, idle: Array) -> void:
	var den: Dictionary = dens[den_pos]
	if _raiders_out(den_pos) > 0:
		den.intent = "rest"
		den.intent_left = maxi(int(den.intent_left), 20)
		return
	var prey = _nearest_peasant_near(den_pos, peasant_sight)
	if prey != null:
		# A worker within reach is easier plunder than a fortified hall.
		for a in idle:
			a.chase(prey)
			a.behavior_left = 0
	else:
		var target := _nearest_raid_target(den_pos)
		for a in idle:
			a.assign(target, AgentC.RAID)
			a.behavior_left = 0
	den.intent = "rest"
	den.intent_left = den_raid_rest
	raids_launched += 1
	last_event = "A goblin warband marches out of the wild!"

func _goblin_tick(idle_goblins: Array, mustering: Dictionary) -> void:
	# Personal behavior layer: every idle goblin runs weighted-random states
	# (lurk / wander / prowl / forage) that persist for a state-dependent
	# stretch; combat interrupts them and they hold ground until it passes.
	for a in idle_goblins:
		if a.fighting or a.state != AgentC.IDLE:
			continue
		# Wounded goblins convalesce slowly at the den.
		if a.adjacent_to(a.home) and a.hp < a.max_hp:
			a.heal_cd -= 1
			if a.heal_cd <= 0:
				a.heal_cd = den_heal_ticks
				a.hp = mini(a.hp + 1, a.max_hp)
		# A den gathering a warband holds its goblins at home.
		if mustering.has(a.home):
			continue
		if a.behavior_left > 0:
			a.behavior_left -= 1
			continue
		_roll_goblin_behavior(a)

func _roll_goblin_behavior(g) -> void:
	var weights := {"lurk": 30, "wander": 30, "prowl": 20, "forage": 20}
	var roll := _weighted_intent(weights)
	_goblin_behave(g, roll)

func _goblin_behave(g, roll: String) -> void:
	g.behavior = roll
	match roll:
		"lurk":
			g.behavior_left = 10 + rng.randi_range(0, 20)
		"wander":
			g.assign(_wilds_spot(g.home, 8, g.tile()), AgentC.WANDER)
			g.behavior_left = 15 + rng.randi_range(0, 20)
		"prowl":
			var prey = _nearest_peasant_near(g.tile(), peasant_sight)
			if prey != null:
				g.chase(prey)
				g.behavior_left = 20 + rng.randi_range(0, 20)
				return
			var target := _nearest_raid_target(g.tile())
			if target.x < 0:
				_goblin_behave(g, "wander")
				return
			var spot := _toward_spot(g.tile(), target)
			g.assign(spot, AgentC.PROWL)
			g.behavior_left = 20 + rng.randi_range(0, 20)
		"forage":
			var spot := _forage_spot(g.home)
			g.assign(spot, AgentC.FORAGE)
			g.behavior_left = 40

func _wilds_spot(center: Vector2i, radius: int, from: Vector2i) -> Vector2i:
	for i in 10:
		var p := center + Vector2i(rng.randi_range(-radius, radius), rng.randi_range(-radius, radius))
		if _open_ground(p):
			return p
	return center

func _toward_spot(from: Vector2i, farm: Vector2i) -> Vector2i:
	# A step that is vaguely on the way to the farm — scouts circle, they do
	# not beeline.
	for i in 10:
		var p := from + Vector2i(rng.randi_range(-6, 6), rng.randi_range(-6, 6))
		if _open_ground(p) \
				and Vector2(p).distance_squared_to(Vector2(farm)) \
					< Vector2(from).distance_squared_to(Vector2(farm)):
			return p
	return from

func _forage_spot(den_pos: Vector2i) -> Vector2i:
	# Berries and grubs: prefer forest near the den, settle for any open
	# ground near it. Sample rather than sweep — a big map has plenty.
	for i in 20:
		var p: Vector2i = den_pos + Vector2i(
			rng.randi_range(-10, 10), rng.randi_range(-10, 10))
		if world.in_bounds(p) and world.get_terrain(p) == world.FOREST \
				and building_origin_at(p).x < 0:
			return p
	return _wilds_spot(den_pos, 8, den_pos)

func _open_ground(p: Vector2i) -> bool:
	if world == null or not world.in_bounds(p):
		return false
	var t: int = world.get_terrain(p)
	return (t == world.GRASS or t == world.FOREST) and building_origin_at(p).x < 0

func _nearest_complete(kind: String, from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.kind != kind or not b.complete:
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _nearest_raid_target(from: Vector2i, kinds: Array = [],
		exclude := Vector2i(-1, -1)) -> Vector2i:
	# Farms are the raiders' first love: if one is in sight they march on it,
	# even when a house lies closer. With no farm in sight they hit whatever
	# building is nearest instead.
	if kinds.is_empty():
		kinds = RAIDABLE_KINDS
	var farm := _nearest_raidable(from, ["farm"], exclude)
	if farm.x >= 0:
		var sight_sq := RAID_FARM_SIGHT * RAID_FARM_SIGHT
		if Vector2(farm).distance_squared_to(Vector2(from)) <= sight_sq:
			return farm
	var target := _nearest_raidable(from, kinds, exclude)
	if target.x >= 0:
		return target
	return farm

func _nearest_raidable(from: Vector2i, kinds: Array,
		exclude := Vector2i(-1, -1)) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in buildings:
		var b: Dictionary = buildings[p]
		if p == exclude or not b.complete or not kinds.has(b.kind):
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func raid_strike(p: Vector2i, goblin) -> bool:
	# A warband hammers at the structure it reached. Only the blow that drops
	# it to ruin razes the building and pockets the loot. Sites still under
	# construction are left alone — there is nothing to loot there.
	if not buildings.has(p) or not buildings[p].complete:
		return true
	var b: Dictionary = buildings[p]
	var footprint := building_rect(p, b.kind)
	goblin.swing_target = Vector2(footprint.position) + Vector2(footprint.size) * 0.5
	var damage: int = maxi(1, monster_melee_damage(goblin))
	b.hp = maxi(0, int(b.get("hp", building_max_hp(b.kind))) - damage)
	_combat_feedback(p, "hit", damage, "foe")
	if int(b.hp) > 0:
		return false
	var loot := 0
	match b.kind:
		"farm":
			loot = farm_plunder
			goblin.loot_kind = "food"
		"house", "guardhouse":
			loot = mini(gold, house_plunder)
			gold -= loot
			goblin.loot_kind = "gold"
	_raze_building(p)
	goblin.carrying = loot
	return true

func _remove_building(p: Vector2i) -> Dictionary:
	if not buildings.has(p):
		return {}
	var b: Dictionary = buildings[p]
	if b.complete:
		match b.kind:
			"farm":
				farms -= 1
			"house":
				houses -= 1
				pop_cap = maxi(1, pop_cap - house_capacity_pop)
			"guardhouse":
				_remove_guards_of(p)
			"tavern":
				taverns -= 1
			"market":
				markets -= 1
			"shrine":
				shrines -= 1
			"graveyard":
				graveyards = maxi(0, graveyards - 1)
				_remove_home_agents(p, ["undead"])
			"sewers":
				sewers = maxi(0, sewers - 1)
				_remove_home_agents(p, ["rat"])
	var rect := building_rect(p, String(b.get("kind", "")))
	buildings.erase(p)
	_eject_occupants(p, rect)
	return b

func _remove_home_agents(home_pos: Vector2i, kinds: Array) -> void:
	for a in agents:
		if a.home == home_pos and kinds.has(a.kind) and not _removals.has(a):
			_removals.append(a)

func _raze_building(p: Vector2i) -> void:
	var b := _remove_building(p)
	buildings_razed += 1
	last_event = "Goblins razed the %s!" % b.kind

func demolish_building(p: Vector2i) -> bool:
	# The player may clear any friendly structure except the Palace. There is
	# no refund: demolition is a way to correct a layout, not a bank.
	var b: Dictionary = buildings.get(p, {})
	if b.is_empty():
		last_event = "There is no building to demolish"
		return false
	if b.kind == "castle":
		last_event = "The Palace cannot be demolished"
		return false
	_remove_building(p)
	buildings_demolished += 1
	last_event = "The %s is demolished" % String(b.kind).replace("_", " ")
	return true

func _remove_guards_of(p: Vector2i) -> void:
	for a in agents:
		if a.kind == "guard" and a.home == p and not _removals.has(a):
			_removals.append(a)

func raid_returned(goblin) -> void:
	# Warband survivors regroup at the den; a raid that lands loot makes the
	# den grow bolder (bigger musters, bolder moods next time).
	var loot: int = goblin.carrying
	goblin.state = AgentC.IDLE
	goblin.purpose = ""
	deliver(goblin)
	if loot > 0 and dens.has(goblin.home):
		var den: Dictionary = dens[goblin.home]
		if int(den.level) < den_max_level:
			den.level = int(den.level) + 1
			last_event = "The goblin den grows bolder"

func _assign_guards() -> void:
	var gobs := []
	var guards := []
	for a in agents:
		if a.kind == "goblin":
			gobs.append(a)
		elif a.kind == "guard":
			guards.append(a)
	# Spread out: a goblin already engaged attracts fewer new guards.
	var engaged := {}
	for g in guards:
		if g.purpose == AgentC.INTERCEPT and g.target_agent != null \
				and agents.has(g.target_agent):
			engaged[g.target_agent] = int(engaged.get(g.target_agent, 0)) + 1
	for g in guards:
		if g.state == AgentC.FLEEING:
			continue
		if g.purpose == AgentC.INTERCEPT:
			var quarry = g.target_agent
			var quarry_valid: bool = quarry != null and agents.has(quarry) \
				and quarry.kind == "goblin" and quarry.state != AgentC.FLEEING \
				and _guard_quarry_in_leash(g, quarry)
			if not quarry_valid:
				# The quarry fell, broke and ran, or left the watch's leash:
				# guards defend the realm, not the wilds.
				g.target_agent = null
				g.purpose = ""
				g.state = AgentC.IDLE
			elif not g.adjacent_to(quarry.tile()):
				var t: Vector2i = quarry.tile()
				if t != g.target:
					g.target = t
					g.path = path_for(g, t)
			continue
		if g.state != AgentC.IDLE:
			continue
		var gob = _pick_goblin(gobs, g.tile(), engaged, g)
		if gob != null:
			engaged[gob] = int(engaged.get(gob, 0)) + 1
			g.chase(gob)
			continue
		if g.behavior_left > 0:
			g.behavior_left -= 1
			continue
		_roll_guard_behavior(g)

func _roll_guard_behavior(g) -> void:
	# The watch has its own weighted moods: walk a round, or stand easy.
	var roll := _weighted_intent({"patrol": 55, "lurk": 45})
	g.behavior = roll
	match roll:
		"lurk":
			g.behavior_left = rng.randi_range(guard_idle_min, guard_idle_max)
		_:
			g.assign(_patrol_spot(g.home), AgentC.PATROL)
			g.behavior_left = rng.randi_range(guard_idle_min, guard_idle_max)

func _within_leash(t: Vector2i) -> bool:
	return Vector2(t).distance_to(Vector2(keep_pos)) <= guard_leash

func _guard_quarry_in_leash(g, gob) -> bool:
	# A guard's leash runs around the Palace and around his own
	# guardhouse — the beat he patrols. Anchoring only to the Palace
	# left a frontier guardhouse (raised beside a treeline grove or
	# ranger hut, beyond the Palace leash) patrolling within a tile
	# of a raider hammering that hall while officially ignoring him.
	# A raider striking the far side of a hall inside the leash counts
	# through the building he is after, not just the tile he stands
	# on: the doorstep on the wild side of a wide hall can sit beyond
	# the leash line the hall itself sits inside. That doorstep slack
	# is bounded — a warband still marching in from the wilds is not
	# chased out to meet it; the watch falls on it near the hall.
	var anchors := [keep_pos]
	if g.home != keep_pos:
		anchors.append(g.home)
	for anchor in anchors:
		var gob_d := Vector2(gob.tile()).distance_to(Vector2(anchor))
		if gob_d <= guard_leash:
			return true
		if gob_d <= guard_leash + 4.0 and gob.purpose == AgentC.RAID \
				and (gob.state == AgentC.TO_TARGET or gob.state == AgentC.ACTING) \
				and buildings.has(gob.target) \
				and bool(buildings[gob.target].get("complete", false)) \
				and Vector2(gob.target).distance_to(Vector2(anchor)) <= guard_leash:
			return true
	return false

func _guard_respawn() -> void:
	# A guardhouse slowly re-trains its watch after losses. The countdown
	# only runs while short-handed, so a change of training pace takes
	# effect at the next loss.
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.kind != "guardhouse" or not b.complete:
			continue
		var alive := 0
		for a in agents:
			if a.kind == "guard" and a.home == p:
				alive += 1
		if alive >= guards_per_guardhouse:
			if b.has("retrain"):
				b.erase("retrain")
			continue
		if not b.has("retrain"):
			b.retrain = guard_retrain_ticks
		b.retrain = int(b.retrain) - 1
		if int(b.retrain) <= 0:
			_spawn_guard(p)
			b.retrain = guard_retrain_ticks
			last_event = "The guardhouse trains a new watchman"

func _pick_goblin(gobs: Array, from: Vector2i, engaged: Dictionary, guard = null):
	# Nearest goblin still pressing the raid, preferring one no guard is
	# already on. Fleeing stragglers are written off — chasing them drags
	# the watch away from the realm — and so are goblins beyond the leash:
	# the watch never chases into the wilds.
	var best = null
	var best_d := INF
	var best_free = null
	var best_free_d := INF
	for a in gobs:
		if a.state == AgentC.FLEEING:
			continue
		if guard != null:
			if not _guard_quarry_in_leash(guard, a):
				continue
		elif not _within_leash(a.tile()):
			continue
		var d := Vector2(a.tile()).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = a
		if int(engaged.get(a, 0)) == 0 and d < best_free_d:
			best_free_d = d
			best_free = a
	return best_free if best_free != null else best

func _patrol_spot(home: Vector2i) -> Vector2i:
	for i in 8:
		var p := home + Vector2i(rng.randi_range(-guard_patrol_radius, guard_patrol_radius),
			rng.randi_range(-guard_patrol_radius, guard_patrol_radius))
		if world != null and world.in_bounds(p) and world.get_terrain(p) != world.MOUNTAIN \
				and world.get_terrain(p) != world.WATER and building_origin_at(p).x < 0:
			return p
	return home

# --- M6.1: ecology — wild dens, creatures, food chains ----------------------

func is_hostile_den(p: Vector2i) -> bool:
	return dens.has(p) and DEN_KINDS[dens[p].get("kind", "goblin_den")].hostile

func _wild_den_site(kind_key: String, near := Vector2i(-99, -99), near_r := 0,
		clearance := den_civ_clearance, min_keep := den_wild_min) -> Vector2i:
	# A suitable squat for a den: right terrain, clear of every other den
	# and building, and (unless migrating toward prey) far from the keep.
	if DEN_KINDS[kind_key].site == "mountain_edge":
		return _mountain_edge_site(near, near_r, clearance, min_keep)
	var site: String = DEN_KINDS[kind_key].site
	var terrain_want: int = world.GRASS
	if site == "forest":
		terrain_want = world.FOREST
	elif site == "swamp":
		terrain_want = world.SWAMP
	var best := Vector2i(-1, -1)
	var pool := []
	for y in world.size_y:
		for x in world.size_x:
			var p := Vector2i(x, y)
			if world.get_terrain(p) != terrain_want or dens.has(p) \
					or building_origin_at(p).x >= 0 or terrain_works.has(p):
				continue
			if near_r <= 0:
				if Vector2(p).distance_to(Vector2(keep_pos)) < min_keep:
					continue
			elif Vector2(p).distance_to(Vector2(near)) > near_r:
				continue
			var near_civ := false
			for b in buildings:
				if Vector2(b).distance_to(Vector2(p)) < clearance:
					near_civ = true
					break
			if near_civ:
				continue
			pool.append(p)
	if pool.is_empty():
		return best
	return pool[rng.randi_range(0, pool.size() - 1)]

func _reachable_mountain_edges() -> Array:
	# Mountain shoulders with a walkable doorstep and a real route to the
	# realm. Reachability only changes when terrain changes, so cache it.
	if _edge_cache_version == world.version:
		return _edge_cache
	_edge_cache = []
	for s in world.mountain_edge_sites():
		var door := den_doorstep(s, keep_pos)
		if find_path(door, keep_pos).is_empty():
			continue
		_edge_cache.append([s, door])
	_edge_cache_version = world.version
	return _edge_cache

func _mountain_edge_pool(clearance := den_civ_clearance,
		min_keep := den_wild_min) -> Array:
	# Reachable mountain shoulders the realm could actually march on — the
	# ground kobolds, gnomes and other hillfolk squat.
	var pool := []
	for entry in _reachable_mountain_edges():
		var s: Vector2i = entry[0]
		var door: Vector2i = entry[1]
		if dens.has(s) or building_origin_at(s).x >= 0:
			continue
		if Vector2(door).distance_to(Vector2(keep_pos)) < min_keep:
			continue
		var near_civ := false
		for b in buildings:
			if Vector2(b).distance_to(Vector2(door)) < clearance:
				near_civ = true
				break
		if near_civ:
			continue
		pool.append(s)
	return pool

func _mountain_edge_site(near := Vector2i(-99, -99), near_r := 0,
		clearance := den_civ_clearance, min_keep := den_wild_min) -> Vector2i:
	var pool := _mountain_edge_pool(clearance, min_keep)
	if near_r > 0:
		var near_pool := []
		for p in pool:
			if Vector2(p).distance_to(Vector2(near)) <= near_r:
				near_pool.append(p)
		pool = near_pool
	if pool.is_empty():
		return Vector2i(-1, -1)
	return pool[rng.randi_range(0, pool.size() - 1)]

func _seed_wild_dens() -> void:
	# Seed enough lairs to fill the map at its original density, then let the
	# ecology's own regrowth top it up from there. Candidate sites are pooled
	# once so filling a large map does not rescan every tile for every lair.
	var pools := _wild_seed_pools()
	for _round in map_area_scale:
		_seed_wild_round(pools)
	wild_respawn_rest_left = wild_den_rest + rng.randi_range(0, 120)

func _seed_challenge_dens(dice: RandomNumberGenerator) -> void:
	var candidates := RollC.enemy_pool(DEN_KINDS)
	var total_types := candidates.size()
	var pools := _wild_seed_pools()
	var roster_size := dice.randi_range(2, total_types - 1)
	# Find a site for each selected type before filling its quota. On maps
	# missing a habitat the draw can fall through to another kind.
	while not candidates.is_empty() and challenge.enemies.size() < roster_size:
		var kind := RollC.draw(candidates, dice)
		if _seed_challenge_den(kind, pools):
			challenge.enemies.append(kind)
	challenge.density_multiplier = 1.0 + (total_types - challenge.enemies.size()) * RollC.DENSITY_PER_OMISSION
	for kind in challenge.enemies:
		var base := den_seed_count if kind == "goblin_den" else map_area_scale
		var count := roundi(int(base) * _challenge_density())
		for i in range(1, count):
			if not _seed_challenge_den(kind, pools):
				break
	# Keep the neutral food chains when the roll includes their predators.
	for pair in [["wolf_den", "rabbit_warren"], ["owlbear_den", "frog_den"]]:
		if challenge.enemies.has(pair[0]):
			for i in map_area_scale:
				if not _seed_challenge_den(pair[1], pools):
					break
	den_respawn_rest_left = den_respawn_rest
	wild_respawn_rest_left = wild_den_rest

func _seed_challenge_den(kind: String, pools: Dictionary) -> bool:
	var site := _pick_goblin_den_site() if kind == "goblin_den" else _challenge_den_site(kind, pools)
	if site.x < 0:
		return false
	if kind == "goblin_den":
		_place_goblin_den(site)
	else:
		_place_wild_den(kind, site)
	return true

func _challenge_den_site(kind: String, pools: Dictionary) -> Vector2i:
	var row: Dictionary = DEN_KINDS[kind]
	var terrain: String = "mountain" if row.site == "mountain_edge" else row.site
	for i in 12:
		var p := _pop_seed_site(pools, terrain)
		if p.x < 0:
			p = _pop_seed_site(pools, terrain, keep_pos, 0, 2, 4)
		if p.x < 0:
			break
		if row.has("habitat") and not _habitat_ok(p, row.habitat):
			continue
		var doorstep := siege_tile_for(p, keep_pos)
		if doorstep.x >= 0 and not find_path(doorstep, keep_pos).is_empty():
			return p
	return Vector2i(-1, -1)

func _challenge_density() -> float:
	return challenge.get("density_multiplier", 1.0)

func _challenge_purge_target(kind: String) -> bool:
	if challenge.is_empty():
		return false
	var goal: Dictionary = challenge.goal
	return goal.get("type") == "purge" and goal.get("kind") == kind

func _challenge_den_allowed(kind: String) -> bool:
	if challenge.is_empty():
		return true
	return not _challenge_purge_target(kind) and (challenge.enemies.has(kind) \
		or DEN_KINDS[kind].get("role") == "prey")

func _wild_seed_pools() -> Dictionary:
	var pools := {"grass": [], "forest": [], "swamp": [], "mountain": []}
	for y in world.size_y:
		for x in world.size_x:
			var p := Vector2i(x, y)
			var t: int = world.get_terrain(p)
			var key := ""
			if t == world.GRASS:
				key = "grass"
			elif t == world.FOREST:
				key = "forest"
			elif t == world.SWAMP:
				key = "swamp"
			else:
				continue
			if dens.has(p) or building_origin_at(p).x >= 0 or terrain_works.has(p):
				continue
			pools[key].append(p)
	for entry in _reachable_mountain_edges():
		var s: Vector2i = entry[0]
		if dens.has(s) or building_origin_at(s).x >= 0:
			continue
		pools["mountain"].append(s)
	return pools

func _pop_seed_site(pools: Dictionary, key: String, near := Vector2i(-99, -99),
		near_r := 0, clearance := den_civ_clearance,
		min_keep := den_wild_min, proximity_bias := 0.0) -> Vector2i:
	var pool: Array = pools.get(key, [])
	if pool.is_empty():
		return Vector2i(-1, -1)
	# Collect every valid candidate first, so a proximity bias can weight
	# the draw instead of hard-cutting the map into near/far bands.
	var candidates := []
	for idx in pool.size():
		var p: Vector2i = pool[idx]
		if dens.has(p):
			continue
		var probe := p
		if key == "mountain":
			probe = den_doorstep(p, keep_pos)
		if near_r > 0:
			if Vector2(p).distance_to(Vector2(near)) > near_r:
				continue
		if Vector2(probe).distance_to(Vector2(keep_pos)) < min_keep:
			continue
		var near_civ := false
		for b in buildings:
			if Vector2(b).distance_to(Vector2(probe)) < clearance:
				near_civ = true
				break
		if near_civ:
			continue
		candidates.append([idx, p])
	if candidates.is_empty():
		return Vector2i(-1, -1)
	var pick_idx := 0
	if proximity_bias > 0.0:
		# Weighted draw: closer sites are somewhat more likely, but the
		# long tail keeps far sites in play.
		var weights := []
		var total := 0.0
		for c in candidates:
			var p: Vector2i = c[1]
			var probe := p
			if key == "mountain":
				probe = den_doorstep(p, keep_pos)
			var dist := Vector2(probe).distance_to(Vector2(keep_pos))
			var w := 1.0 / (dist + proximity_bias)
			weights.append(w)
			total += w
		var roll := rng.randf() * total
		var acc := 0.0
		for i in weights.size():
			acc += weights[i]
			if roll <= acc:
				pick_idx = i
				break
	else:
		pick_idx = rng.randi_range(0, candidates.size() - 1)
	var chosen: Array = candidates[pick_idx]
	pool.remove_at(int(chosen[0]))
	return chosen[1]

func _seed_wild_round(pools: Dictionary) -> void:
	# The starting wilds hold prey and a predator: a warren to graze and a
	# wolf pack to stalk it. Spiders arrive only with the regrowth. Some
	# worlds have no deep forest; the seed falls back to shallower ground
	# rather than leaving the wilds empty.
	var warren := _pop_seed_site(pools, "grass")
	if warren.x < 0:
		warren = _pop_seed_site(pools, "grass", Vector2i(-99, -99), 0, 4, 8)
	if warren.x >= 0:
		_place_wild_den("rabbit_warren", warren)
	var woods := _pop_seed_site(pools, "forest")
	if woods.x < 0:
		woods = _pop_seed_site(pools, "forest", Vector2i(-99, -99), 0, 4, 8)
	if woods.x >= 0:
		_place_wild_den("wolf_den", woods)
	# Marshes: a frog pond and the owlbear that stalks it. Draining the bog
	# unwinds the chain — frogs lose their ground, the owlbear loses its
	# frogs and ranges toward the farms.
	var pond := _pop_seed_site(pools, "swamp")
	if pond.x < 0:
		pond = _pop_seed_site(pools, "swamp", Vector2i(-99, -99), 0, 4, 8)
	if pond.x >= 0:
		_place_wild_den("frog_den", pond)
		var screech := _pop_seed_site(pools, "forest", pond, 8)
		if screech.x < 0:
			screech = _pop_seed_site(pools, "forest")
		if screech.x >= 0:
			_place_wild_den("owlbear_den", screech)
	# The old feud: a kobold burrow and a gnome enclave squat neighbouring
	# hill shoulders — claims nearly overlapping from the start, so the
	# tension ledger has something to grind on.
	var kb := _pop_seed_site(pools, "mountain", keep_pos, 0, den_civ_clearance, den_wild_min, 80.0)
	if kb.x >= 0:
		var gn := _pop_seed_site(pools, "mountain", kb, den_claim_radius)
		if gn.x < 0:
			gn = _pop_seed_site(pools, "mountain")
		if gn.x >= 0:
			_place_wild_den("kobold_den", kb)
			_place_wild_den("gnome_enclave", gn)
		else:
			pools["mountain"].append(kb)
	# Roads are dangerous: a bandit camp squats the nearer wilds, and a coven
	# haunts the woods closest to the settled fields — both within striking
	# distance of the realm's traffic from the first day.
	var camp := _pop_seed_site(pools, "grass", keep_pos, 0, den_civ_clearance, 10, 60.0)
	if camp.x < 0:
		camp = _pop_seed_site(pools, "grass")
	if camp.x >= 0:
		_place_wild_den("bandit_camp", camp)
	var coven := _pop_seed_site(pools, "forest", keep_pos, 40)
	if coven.x < 0:
		coven = _pop_seed_site(pools, "forest")
	if coven.x >= 0:
		_place_wild_den("hag_coven", coven)

func _place_wild_den(kind_key: String, p: Vector2i, food := wild_den_food_start) -> void:
	dens[p] = {
		"kind": kind_key,
		"level": 1,
		"hp": den_hp,
		"max_hp": den_hp,
		"food": food,
		"gold": 0,
		"unmet": 0,
		"regrow": 0,
	}
	var role: String = DEN_KINDS[kind_key].get("role", "")
	if role == "prey" or role == "predator":
		var unit: String = DEN_KINDS[kind_key].unit
		for i in (2 if unit != "spider" else 1):
			_spawn_creature(unit, p)
	elif role == "raider":
		_spawn_bandit(p)
	if not fog_enabled or not explored[p.y * world.size_x + p.x]:
		return
	# Charted ground at placement time: count it as spotted land only.
	if DEN_KINDS[kind_key].spies_as != "":
		last_event = DEN_KINDS[kind_key].spies_as

func _wild_respawn_tick() -> void:
	if wild_respawn_rest_left > 0:
		wild_respawn_rest_left -= 1
		return
	if _count_wild_dens() >= wild_dens_max * _challenge_density():
		return
	if not _try_spawn_wild_den():
		wild_respawn_rest_left = 30 + rng.randi_range(0, 60)

func _count_wild_dens() -> int:
	var n := 0
	for p in dens:
		if dens[p].get("kind", "goblin_den") != "goblin_den":
			n += 1
	return n

func _try_spawn_wild_den() -> bool:
	if rng.randf() > wild_spawn_chance:
		return false
	var weights := wild_spawn_weights
	if not challenge.is_empty():
		weights = {}
		for kind in wild_spawn_weights:
			if wild_spawn_weights[kind] > 0 and _challenge_den_allowed(kind):
				weights[kind] = wild_spawn_weights[kind]
		if weights.is_empty():
			return false
	var kind_key := _weighted_intent(weights)
	var p := _wild_den_site(kind_key)
	if p.x < 0:
		return false
	# Hill folk do not resettle on a rival's doorstep: the seeded feud is a
	# story beat, but endless respawn judder would keep the tinkers locked
	# behind their walls forever. Keep new dens clear of enemy claims.
	if kind_key == "kobold_den" or kind_key == "gnome_enclave":
		var rival_kind := "gnome_enclave" if kind_key == "kobold_den" \
				else "kobold_den"
		var rival := _nearest_den_of_kind(rival_kind, p)
		if rival.x >= 0 and Vector2(p).distance_to(Vector2(rival)) \
				<= float(den_claim_radius + 1):
			return false
	_place_wild_den(kind_key, p)
	wild_dens_spawned += 1
	wild_respawn_rest_left = wild_den_rest + rng.randi_range(0, 120)
	return true

func _wild_dens_tick() -> void:
	# Wild den upkeep: prey larders regrow from the land; every den counts
	# unmet needs while empty and, past the threshold, moves on or dies off.
	for p in dens.keys():
		var den: Dictionary = dens[p]
		var kind_key: String = den.get("kind", "goblin_den")
		if kind_key == "goblin_den":
			continue # goblins raid instead of migrating; hunger drives them
		if _challenge_purge_target(kind_key):
			continue # Objective lairs stay put until the realm destroys them.
		var row: Dictionary = DEN_KINDS[kind_key]
		if row.role == "prey":
			den.regrow = int(den.regrow) + 1
			if int(den.regrow) >= prey_regrow_ticks:
				den.regrow = 0
				den.food = mini(int(den.food) + 1, prey_food_cap)
		elif row.role == "predator" and int(den.food) > 0:
			# A pack eats: the larder drains between kills, so hunger (and
			# therefore hunting) comes round on its own.
			den.upkeep = int(den.get("upkeep", predator_upkeep_ticks)) - 1
			if int(den.upkeep) <= 0:
				den.upkeep = predator_upkeep_ticks
				den.food = int(den.food) - 1
		# Larder-keepers and land-bound lairs migrate or starve; traders
		# and raiders live off their wits (and other people's purses).
		if not ["prey", "predator", "thief", "curser"].has(row.role):
			continue
		var fed: bool = int(den.food) > 0
		# Some lairs also need the land itself: a drained marsh drowns the
		# frogs as surely as an empty larder. Checked on a short stagger so
		# a full wilderness does not scan every claim every tick.
		if fed and row.has("habitat"):
			# Terrain changes invalidate the cached verdict at once; between
			# changes the claim is only re-scanned on a short stagger.
			if int(den.get("habitat_version", -1)) != world.version:
				den.habitat_version = world.version
				den.land_ok = _habitat_ok(p, row.habitat)
			else:
				var check_in := int(den.get("habitat_check", 0)) - 1
				if check_in <= 0:
					den.habitat_check = 2
					den.land_ok = _habitat_ok(p, row.habitat)
			if not bool(den.get("land_ok", true)):
				fed = false
		if fed:
			den.unmet = 0
			continue
		den.unmet = int(den.unmet) + 1
		if int(den.unmet) >= den_migrate_ticks:
			var dest := _migration_site(p, den)
			if dest.x < 0:
				_starve_den(p, den)
			else:
				_migrate_den(p, den, dest)
	_wild_respawn_tick()

func _habitat_ok(p: Vector2i, habitat: Dictionary) -> bool:
	# A den's land need: count suitable terrain within its claim. Draining
	# the bog under a frog pond is how the marsh chain starts collapsing.
	var want: int = world.SWAMP
	if habitat.get("terrain", "swamp") == "forest":
		want = world.FOREST
	elif habitat.get("terrain", "swamp") == "grass":
		want = world.GRASS
	var r: int = int(habitat.get("radius", den_claim_radius))
	var n := 0
	var tiles: PackedByteArray = world.tiles
	var sx: int = world.size_x
	var sy: int = world.size_y
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy > r * r:
				continue
			var q := p + Vector2i(dx, dy)
			if q.x >= 0 and q.y >= 0 and q.x < sx and q.y < sy \
					and tiles[q.y * sx + q.x] == want:
				n += 1
	return n >= int(habitat.get("min", 1))

func _migration_site(p: Vector2i, den: Dictionary) -> Vector2i:
	# Where a starving den moves: predators follow their prey (a warren of
	# rabbits, say); wolves with no warrens left stalk toward the farm
	# stores, or else roam the far wilds and raid from there; prey dens
	# seek fresh meadows. Spiders with no goblin dens to snare have
	# nowhere to go — they starve.
	var kind_key: String = den.get("kind", "goblin_den")
	var row: Dictionary = DEN_KINDS[kind_key]
	if row.role == "thief":
		# A hungry burrow follows the chickens: squat the hills above the
		# nearest farm, or find fresh hills to skulk in.
		var farm := _nearest_complete("farm", p)
		if farm.x >= 0:
			var near_farm := _mountain_edge_site(farm, 12, 3, 8)
			if near_farm.x >= 0:
				return near_farm
		return _mountain_edge_site()
	if row.role == "predator":
		var prey := _nearest_prey_den(p, row.diet)
		if prey.x >= 0:
			return _wild_den_site(kind_key, prey, 6)
		if row.has("fallback"):
			var farm := _nearest_complete(row.fallback, p)
			if farm.x >= 0:
				var near_farm := _wild_den_site(kind_key, farm, 7, 2)
				if near_farm.x >= 0:
					return near_farm
			return _wild_den_site(kind_key)
		return Vector2i(-1, -1)
	return _wild_den_site(kind_key)

func _migrate_den(p: Vector2i, den: Dictionary, dest: Vector2i) -> void:
	dens.erase(p)
	dens[dest] = den
	# A posted bounty follows the lair it was put on.
	if bounties.has(p):
		bounties[dest] = bounties[p]
		bounties.erase(p)
	den.unmet = 0
	for a in agents:
		if a.kind == "creature" and a.home == p:
			a.home = dest
	dens_migrated += 1
	last_event = "The %s moved on to richer grounds" % DEN_KINDS[den.kind].title

func _starve_den(p: Vector2i, den: Dictionary) -> void:
	dens.erase(p)
	# A lair that dies off on its own takes its posted flag with it.
	bounties.erase(p)
	_thaw_separated_feud()
	dens_starved += 1
	for a in agents:
		if a.kind == "creature" and a.home == p and not _removals.has(a):
			_removals.append(a)
	last_event = "The %s has starved out of the wilds" % DEN_KINDS[den.kind].title

func _nearest_prey_den(from: Vector2i, diet: Array) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in dens:
		if not diet.has(dens[p].get("kind", "")):
			continue
		if int(dens[p].food) <= 0:
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _hunters_out(den_pos: Vector2i) -> int:
	var n := 0
	for a in agents:
		if a.kind == "creature" and a.home == den_pos \
				and a.purpose == AgentC.HUNT:
			n += 1
	return n

func _hunt_target(a) -> Vector2i:
	var den: Dictionary = dens.get(a.home, {})
	var row: Dictionary = DEN_KINDS.get(den.get("kind", ""), {})
	if not row.has("diet"):
		return Vector2i(-1, -1)
	var prey := _nearest_prey_den(a.home, row.diet)
	if prey.x >= 0:
		return prey
	if row.has("fallback"):
		var farm := _nearest_complete(row.fallback, a.tile())
		if farm.x >= 0 and not _ranger_calm_at(farm):
			return farm
	return Vector2i(-1, -1)

func _predator_live_prey(a):
	# Predators prey on wildlife, goblins, or people, whichever is closest.
	var best = null
	var best_d := INF
	for e in agents:
		if e == a or e.hp <= 0 or _removals.has(e):
			continue
		var edible := false
		if e.kind == "creature" and e.species != a.species:
			edible = true
		elif e.kind == "goblin" or e.kind == "bandit":
			edible = true
		elif e.kind == "peasant" and e.kingdom_owned:
			edible = true
		elif e.kind == "hero" and e.kingdom_owned:
			edible = true
		elif e.kind == "guard":
			edible = true
		if not edible:
			continue
		var d := Vector2(e.tile()).distance_squared_to(Vector2(a.tile()))
		if d < best_d:
			best_d = d
			best = e
	return best

func _predator_hunt_pick(a):
	var den_target := _hunt_target(a)
	var live = _predator_live_prey(a)
	var den_d := INF
	var live_d := INF
	if den_target.x >= 0:
		den_d = Vector2(den_target).distance_squared_to(Vector2(a.tile()))
	if live != null:
		live_d = Vector2(live.tile()).distance_squared_to(Vector2(a.tile()))
	if live != null and live_d <= den_d:
		return {"kind": "live", "target": live}
	if den_target.x >= 0:
		return {"kind": "den", "target": den_target}
	if live != null:
		return {"kind": "live", "target": live}
	return null

func hunt_strike(p: Vector2i, hunter) -> void:
	# The predator takes what it can from its prey's larder — or, when the
	# wild prey is gone, strips a farm's stores (no torch, no raze: the
	# wolves want meat, not ashes).
	var taken := 0
	if dens.has(p):
		taken = mini(creature_stats[hunter.species].carry, int(dens[p].food))
		dens[p].food = int(dens[p].food) - taken
	elif buildings.has(p) and buildings[p].complete:
		taken = farm_plunder
		last_event = "%s strip a farm's stores in the night!" % _species_title(hunter.species)
	hunts_made += 1
	hunter.carrying = taken
	hunter.loot_kind = "food"

func _species_title(species: String) -> String:
	match species:
		"wolf":
			return "Wolves"
		"owlbear":
			return "Owlbears"
		"spider":
			return "Giant spiders"
		_:
			return species.capitalize() + "s"

func _predator_claim_kill(target) -> void:
	# A predator that brought down live prey hauls the carcass home for food.
	if target == null:
		return
	var best = null
	var best_d := INF
	for a in agents:
		if a.kind != "creature" or _removals.has(a) or a.hp <= 0:
			continue
		if not _is_predator_creature(a):
			continue
		if a.purpose != AgentC.HUNT:
			continue
		if a.target_agent != target and not a.adjacent_to(target.tile()):
			continue
		var d := Vector2(a.tile()).distance_squared_to(Vector2(target.tile()))
		if d < best_d:
			best_d = d
			best = a
	if best == null:
		return
	best.carrying = creature_stats[best.species].carry
	best.loot_kind = "food"
	best.target_agent = null
	best.state = AgentC.RETURNING
	best.purpose = AgentC.HUNT
	best.path = path_for(best, best.home)
	hunts_made += 1

func _wild_creatures_tick() -> void:
	# Beasts idle on alternating ticks; their state clocks still count real
	# ticks, so the wilderness stays lively without scanning twice as often.
	if tick % 2 != 0:
		return
	for a in agents:
		if a.kind != "creature":
			continue
		if a.hp <= 0 or _removals.has(a):
			continue
		# A predator with live prey keeps tracking it until combat resolves
		# the kill; it does not wander off or re-roll while the chase is on.
		if a.purpose == AgentC.HUNT and a.target_agent != null:
			var quarry = a.target_agent
			if quarry == null or _removals.has(quarry) or quarry.hp <= 0 \
					or not _creature_prey_target(a, quarry):
				a.target_agent = null
				a.state = AgentC.IDLE
				a.purpose = ""
				a.path = []
				a.behavior_left = 0
			elif a.adjacent_to(quarry.tile()):
				# In striking range: hold and let combat land the kill.
				a.state = AgentC.IDLE
				a.path = []
			else:
				if quarry.tile() != a.target or a.path.is_empty():
					a.target = quarry.tile()
					a.path = path_for(a, a.target)
				a.state = AgentC.TO_TARGET
			continue
		if a.state != AgentC.IDLE:
			continue
		if a.behavior_left > 0:
			a.behavior_left -= 2
			continue
		_roll_creature_behavior(a)

func _roll_creature_behavior(a) -> void:
	var den: Dictionary = dens.get(a.home, {})
	var row: Dictionary = DEN_KINDS.get(den.get("kind", ""), {})
	var role: String = row.get("role", "")
	if role == "":
		# A lair cleared out from under its beasts: rabbits and frogs still
		# graze, everything else falls back to hunting.
		role = "prey" if (a.species == "rabbit" or a.species == "frog") \
			else "predator"
	if role == "prey":
		var roll := _weighted_intent({"graze": 60, "wander": 25, "lurk": 15})
		match roll:
			"graze":
				a.assign(_graze_spot(a.home), AgentC.FORAGE)
				a.behavior_left = 40
			"wander":
				a.assign(_wilds_spot(a.home, 5, a.tile()), AgentC.WANDER)
				a.behavior_left = 15 + rng.randi_range(0, 15)
			_:
				a.behavior = "lurk"
				a.behavior_left = 10 + rng.randi_range(0, 20)
		return
	# Predators: hunt when hungry, and also opportunistically when prey is
	# close. They prey on wildlife, goblins, or people, whichever is closest.
	var food := int(den.get("food", 0))
	var max_hunters := 1
	if food <= predator_starving_food:
		max_hunters = 2
	elif food <= predator_hungry_food:
		max_hunters = 1
	else:
		max_hunters = 1
	var want_hunt := food <= PREDATOR_HUNGRY_FOOD
	if not want_hunt:
		# Opportunistic: take a nearby target sometimes even when fed.
		want_hunt = rng.randi_range(0, 100) < 35
	if want_hunt and _hunters_out(a.home) < max_hunters:
		var pick = _predator_hunt_pick(a)
		if pick != null:
			if pick.kind == "live":
				a.chase(pick.target)
				a.purpose = AgentC.HUNT
				a.behavior_left = 80
			else:
				a.assign(pick.target, AgentC.HUNT)
				a.behavior_left = 80
			return
	var roll := _weighted_intent({"lurk": 45, "wander": 55})
	if roll == "lurk":
		a.behavior = "lurk"
		a.behavior_left = 15 + rng.randi_range(0, 20)
	else:
		a.assign(_wilds_spot(a.home, 6, a.tile()), AgentC.WANDER)
		a.behavior_left = 15 + rng.randi_range(0, 20)

func _graze_spot(den_pos: Vector2i) -> Vector2i:
	# Meadow browse: prefer open grass near the den, settle for any open
	# ground around it. Sample rather than sweep — a big map has plenty.
	for i in 16:
		var p: Vector2i = den_pos + Vector2i(
			rng.randi_range(-8, 8), rng.randi_range(-8, 8))
		if _open_ground(p) and world.get_terrain(p) == world.GRASS:
			return p
	return _wilds_spot(den_pos, 6, den_pos)

func _spawn_creature(species_name: String, den_pos: Vector2i) -> void:
	var a = AgentC.new()
	a.species = species_name
	a.setup(self, "creature", den_pos)
	a.home = den_pos
	agents.append(a)

# --- M6.2: factions — tension, the kobold–gnome feud, bandits, hags ---------

func _init_tension() -> void:
	# Normalize the hand-written content keys so every pair lands under the
	# same sorted key no matter which side the content sheet listed first.
	tension = {}
	for k in faction_base_tension:
		var parts: PackedStringArray = k.split("|")
		if parts.size() != 2:
			continue
		tension[_pair_key(parts[0], parts[1])] = int(faction_base_tension[k])

func _pair_key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)

func tension_between(a: String, b: String) -> int:
	return int(tension.get(_pair_key(a, b), 0))

func shift_tension(a: String, b: String, delta: int) -> void:
	# Events nudge the ledger; it never leaves the -3..+3 band.
	if a == b or delta == 0:
		return
	var k := _pair_key(a, b)
	tension[k] = clampi(int(tension.get(k, 0)) + delta, -3, 3)

func _factions_tick() -> void:
	# Grudges and friendships both fade toward indifference over time.
	if tick % tension_decay_ticks == 0:
		for k in tension:
			var v := int(tension[k])
			if v > 0:
				tension[k] = v - 1
			elif v < 0:
				tension[k] = v + 1
	_claim_friction_tick()
	_kobold_tick()
	_gnome_tick()
	_bandit_tick()
	_hag_tick()
	_feud_tick()

func _claim_friction_tick() -> void:
	# Territory is the root of most quarrels: dens of different factions
	# whose claims overlap sour their ledger, tick by tick.
	_claim_left -= 1
	if _claim_left > 0:
		return
	_claim_left = claim_friction_ticks
	var tiles: Array = dens.keys()
	var gnome_truce := _gnome_tribute_active()
	for i in tiles.size():
		var p: Vector2i = tiles[i]
		var f1: String = DEN_KINDS[dens[p].get("kind", "goblin_den")].faction
		if f1 == "wilders":
			continue # beasts do not do politics
		for j in range(i + 1, tiles.size()):
			var q: Vector2i = tiles[j]
			var f2: String = DEN_KINDS[dens[q].get("kind", "goblin_den")].faction
			if f1 == f2 or f2 == "wilders":
				continue
			if gnome_truce and ((f1 == "kobolds" and f2 == "gnomes") \
					or (f1 == "gnomes" and f2 == "kobolds")):
				continue # tribute keeps the hill feud off the ledger
			if Vector2(p).distance_squared_to(Vector2(q)) \
					> den_claim_radius * den_claim_radius:
				continue
			shift_tension(f1, f2, -1)
			claims_felt += 1

func _kobold_tick() -> void:
	# Kobolds filch chickens and shiny things: a burrow's larder grows at a
	# farm's expense — or at a gnome enclave's, which is how the feud keeps
	# its kindling.
	for p in dens:
		var den: Dictionary = dens[p]
		if den.get("kind", "") != "kobold_den":
			continue
		den.theft_left = int(den.get("theft_left", kobold_theft_ticks)) - 1
		if int(den.theft_left) > 0:
			continue
		den.theft_left = kobold_theft_ticks
		var farm := _nearest_complete("farm", p)
		var enclave := _nearest_den_of_kind("gnome_enclave", p)
		# Only a burrow whose claim reaches the enclave can rob it: distant
		# kobolds have no quarrel with the hills' far side.
		var enclave_hot: bool = enclave.x >= 0 \
			and not _gnome_tribute_active() \
			and Vector2(enclave).distance_squared_to(Vector2(p)) \
				<= den_claim_radius * den_claim_radius
		var steal_farm := farm.x >= 0 and not is_cursed(farm)
		if enclave_hot and (not steal_farm or Vector2(enclave).distance_squared_to(Vector2(p))
				< Vector2(farm).distance_squared_to(Vector2(p))):
			# Tinker gold is shinier than chickens.
			var gnomes: Dictionary = dens[enclave]
			var purloined := mini(int(gnomes.gold), 2)
			gnomes.gold = int(gnomes.gold) - purloined
			den.food = int(den.food) + 1 + purloined
			shift_tension("kobolds", "gnomes", -1)
			kobold_thefts += 1
			last_event = "Kobolds pilfer the gnome enclave's workshops!"
		elif steal_farm:
			den.food = int(den.food) + 1
			kobold_thefts += 1
			last_event = "Kobolds raid a farm for chickens and shiny things!"

func _gnome_tick() -> void:
	# Gnome tinkers trade gadgets for coin — until the feud with the kobolds
	# makes the hills too dangerous to trade from.
	for p in dens:
		var den: Dictionary = dens[p]
		if den.get("kind", "") != "gnome_enclave":
			continue
		den.trade_left = int(den.get("trade_left", gnome_trade_ticks)) - 1
		if int(den.trade_left) > 0:
			continue
		den.trade_left = gnome_trade_ticks
		if tension_between("gnomes", "kobolds") <= -2 \
				and not _gnome_tribute_active():
			continue # the feud keeps the tinkers behind their walls
		_credit_gold(gnome_trade_gold)
		den.gold = int(den.gold) + 0 # traded away, not hoarded
		gnome_trades += 1
		last_event = "Gnome tinkers trade their gadgets for coin"

func _feud_tick() -> void:
	# The designed pressure point: once the kobold–gnome ledger sours past
	# the threshold, warbands fall on the enclave. Peace comes from
	# separation (claims stop overlapping, tension drifts back) — or from
	# the hero's sword.
	_feud_left -= 1
	if _feud_left > 0:
		return
	_feud_left = feud_ticks
	if tension_between("kobolds", "gnomes") > -2:
		return
	if _gnome_tribute_active():
		return # paid coin keeps the warbands home
	for p in dens:
		if dens[p].get("kind", "") != "kobold_den":
			continue
		var enclave := _nearest_den_of_kind("gnome_enclave", p)
		if enclave.x < 0:
			continue
		# Warbands march only across contested hills, not the whole map.
		if Vector2(enclave).distance_squared_to(Vector2(p)) \
				> den_claim_radius * den_claim_radius:
			continue
		# Warbands take coin if there is any, otherwise they strip the
		# enclave's larder. With nothing left worth taking, they stay home.
		var gn: Dictionary = dens[enclave]
		if int(gn.gold) > 0:
			var spoils := mini(int(gn.gold), 4)
			gn.gold = int(gn.gold) - spoils
			dens[p].gold = int(dens[p].gold) + spoils
		elif int(gn.food) > 0:
			gn.food = int(gn.food) - 1
			dens[p].food = int(dens[p].food) + 1
		else:
			continue
		feuds_triggered += 1
		last_event = "Kobold warbands fall on the gnome enclave!"
		return

func _feud_anchored() -> bool:
	# The quarrel lives on overlapping claims: at least one burrow and
	# enclave share the same hills.
	for p in dens:
		if dens[p].get("kind", "") != "kobold_den":
			continue
		var enclave := _nearest_den_of_kind("gnome_enclave", p)
		if enclave.x >= 0 and Vector2(enclave).distance_squared_to(Vector2(p)) \
				<= den_claim_radius * den_claim_radius:
			return true
	return false

func _thaw_separated_feud() -> void:
	# Once no burrow and enclave share territory (one side wiped out, or
	# they drifted apart) the old grudge has nothing left to stoke it: the
	# ledger clears, trade reopens and the warbands stop coming. A new
	# burrow moving in later can sour it again.
	if _feud_anchored():
		return
	var k := _pair_key("kobolds", "gnomes")
	if int(tension.get(k, 0)) < 0:
		tension[k] = 0

func _nearest_den_of_kind(kind_key: String, from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in dens:
		if dens[p].get("kind", "") != kind_key:
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _bandit_tick() -> void:
	# Camps muster rough men; idle bandits look for fat purses near camp and
	# shadow the collector (or a loaded hero) until they can lift the purse.
	for p in dens:
		var den: Dictionary = dens[p]
		if den.get("kind", "") != "bandit_camp":
			continue
		if tribute_active(p):
			continue # bought-off camps do not muster
		den.next_muster = int(den.get("next_muster", bandit_muster_ticks)) - 1
		if int(den.next_muster) > 0:
			continue
		den.next_muster = bandit_muster_ticks
		var pop := 0
		for a in agents:
			if a.kind == "bandit" and a.home == p:
				pop += 1
		if pop < 2 + int(den.level):
			_spawn_bandit(p)
	var purses := []
	for a in agents:
		if (a.kind == "collector" or a.kind == "hero") \
				and a.kingdom_owned and int(a.pouch) > 0:
			purses.append(a)
	for a in agents:
		if a.kind != "bandit" or a.fighting:
			continue
		if tribute_active(a.home):
			# Paid tribute: the camp stands down and releases any quarry.
			if a.purpose == AgentC.MUG:
				a.target_agent = null
				a.purpose = ""
				a.state = AgentC.IDLE
				a.path = []
			continue
		if a.purpose == AgentC.MUG:
			var quarry = a.target_agent
			if quarry == null or not agents.has(quarry) \
					or int(quarry.pouch) <= 0:
				a.target_agent = null
				a.purpose = ""
				a.state = AgentC.IDLE
				a.path = []
			elif not a.adjacent_to(quarry.tile()):
				if quarry.tile() != a.target:
					a.target = quarry.tile()
					a.path = path_for(a, a.target)
			continue
		if a.state != AgentC.IDLE:
			continue
		# Wounded bandits lie low at camp and mend.
		if a.adjacent_to(a.home) and a.hp < a.max_hp:
			a.heal_cd -= 1
			if a.heal_cd <= 0:
				a.heal_cd = den_heal_ticks
				a.hp = mini(a.hp + 1, a.max_hp)
		if int(a.behavior_left) > 0:
			a.behavior_left -= 1
			continue
		var victim = _pick_mug_victim(a, purses)
		if victim != null:
			a.chase(victim)
			a.purpose = AgentC.MUG
			continue
		a.assign(_wilds_spot(a.home, 5, a.tile()), AgentC.WANDER)
		a.behavior_left = 30

func _pick_mug_victim(bandit, purses: Array):
	# Tax collectors first: soft targets with full purses. A hero on the
	# road is a fallback — and one who may well turn the ambush around.
	var best = null
	var best_d := INF
	var reach_sq: int = bandit_reach * bandit_reach
	for a in purses:
		if a.kind != "collector" or a.inside.x >= 0:
			continue
		var d := Vector2(a.tile()).distance_squared_to(Vector2(bandit.home))
		if d > reach_sq or d >= best_d:
			continue
		best_d = d
		best = a
	if best != null:
		return best
	for a in purses:
		if a.kind != "hero" or a.inside.x >= 0:
			continue
		var d := Vector2(a.tile()).distance_squared_to(Vector2(bandit.home))
		if d > reach_sq or d >= best_d:
			continue
		best_d = d
		best = a
	return best

func bandit_mug(b) -> void:
	# The lift: a purse lightened on the road, carried home to the camp.
	var victim = b.target_agent
	var take := 0
	if victim != null and agents.has(victim) and int(victim.pouch) > 0:
		take = mini(int(victim.pouch), bandit_take)
		victim.pouch -= take
	b.target_agent = null
	b.carrying = take
	b.loot_kind = "gold"
	if take > 0:
		bandit_mugs += 1
		last_event = "Bandits rob a purse on the road!"
	b.state = AgentC.RETURNING
	b.path = path_for(b, b.home)

func _spawn_bandit(den_pos: Vector2i) -> void:
	var a = AgentC.new()
	a.setup(self, "bandit", den_pos)
	a.home = den_pos
	a.speed = 2.6
	agents.append(a)
	bandits_spawned += 1

func _hag_tick() -> void:
	# Hags do not raid; they wither the fields. A coven curses the nearest
	# farm within reach on a slow clock — the curse halts its harvest until
	# it wears off.
	for p in dens:
		var den: Dictionary = dens[p]
		if den.get("kind", "") != "hag_coven":
			continue
		den.curse_left = int(den.get("curse_left", hag_curse_ticks)) - 1
		if int(den.curse_left) > 0:
			continue
		den.curse_left = hag_curse_ticks
		var farm := _nearest_complete("farm", p)
		if farm.x < 0 or Vector2(farm).distance_to(Vector2(p)) > hag_reach:
			continue
		if is_cursed(farm):
			continue
		buildings[farm].cursed_until = tick + hag_curse_duration
		curses_cast += 1
		last_event = "A hag's curse withers the fields!"

func is_cursed(p: Vector2i) -> bool:
	var b: Dictionary = buildings.get(p, {})
	return not b.is_empty() and int(b.get("cursed_until", 0)) > tick

# --- M4: heroes & attraction ------------------------------------------------

func can_post_explore_bounty(p: Vector2i) -> bool:
	# The flag has to sit on land a hero can actually reach, and only land
	# the realm has not charted yet. Existing flags may be topped up later.
	if not fog_enabled or world == null or not world.in_bounds(p):
		return false
	if explored_at(p):
		return false
	return not find_path(keep_pos, p).is_empty()

func post_explore_bounty(p: Vector2i) -> bool:
	# A bounty on a blank patch of map: heroes are invited to go chart it.
	if not explore_bounties.has(p) and not can_post_explore_bounty(p):
		last_event = "Only reachable uncharted ground can take an explore bounty"
		return false
	if gold < bounty_fee:
		last_event = "Not enough gold for the explore bounty"
		return false
	gold -= bounty_fee
	var net: int = bounty_fee - bounty_overhead
	if explore_bounties.has(p):
		explore_bounties[p].reward += net
	else:
		explore_bounties[p] = {"reward": net}
		explore_bounties_posted += 1
	last_event = "A bounty flag marks uncharted ground!"
	return true

func post_bounty(den_pos: Vector2i) -> bool:
	# The player's one-tap nudge: a flag with gold on it. Heroes weigh it
	# against everything else and decide for themselves. Any lair the realm
	# is not the owner of can be flagged — goblin dens, wild warrens, bandit
	# camps — but never the realm's own buildings.
	if not dens.has(den_pos):
		last_event = "There is no lair to post a bounty on"
		return false
	if gold < bounty_fee:
		last_event = "Not enough gold for the bounty"
		return false
	gold -= bounty_fee
	# The fee funds the flag; only the net amount is ever claimable.
	var net: int = bounty_fee - bounty_overhead
	if bounties.has(den_pos):
		bounties[den_pos].reward += net
	else:
		bounties[den_pos] = {"reward": net}
		bounties_posted += 1
	last_event = "A bounty flag flies over the lair!"
	return true

func _hero_cap_tick() -> void:
	# The population funds the hero ceiling. When the realm is over its
	# means, warn twice (spaced out so the log is readable), then let the
	# heroes' own action table carry the restless off the map.
	var cap := hero_cap()
	var over: int = _count_kind("hero") - cap
	if over <= 0:
		if _hero_over_cap_warnings_left < hero_over_cap_warnings:
			_hero_over_cap_warnings_left = hero_over_cap_warnings
			_hero_over_cap_warn_in = 0
		return
	if _hero_over_cap_warnings_left <= 0:
		return
	if _hero_over_cap_warn_in > 0:
		_hero_over_cap_warn_in -= 1
		return
	_hero_over_cap_warnings_left -= 1
	if _hero_over_cap_warnings_left > 0:
		var label := "hero" if cap == 1 else "heroes"
		last_event = "The realm's %d peasants can support only %d %s; %d too many." \
			% [pop, cap, label, over]
	else:
		last_event = "Heroes grow restless: the realm supports only %d. Some may leave." \
			% cap
	_hero_over_cap_warn_in = hero_over_cap_warning_gap

func _attraction_tick() -> void:
	# The realm's reputation does the recruiting: a periodic roll whose
	# weights come straight from the building mix.
	_hero_attraction_left -= 1
	if _hero_attraction_left > 0:
		return
	_hero_attraction_left = hero_attraction_ticks
	if _count_kind("hero") >= hero_cap():
		return
	var mix := _attraction_mix()
	if mix.is_empty():
		return
	if rng.randf() > hero_arrival_chance:
		return
	_spawn_hero(_weighted_intent(mix))

func _attraction_mix() -> Dictionary:
	var mix := {}
	for p in buildings:
		var b: Dictionary = buildings[p]
		if not b.complete:
			continue
		for cls in hero_classes:
			if not _class_attracted_to(cls, b.kind):
				continue
			# A druid smells a defiled realm from the road and turns back:
			# no point attracting one just to watch it depart next tick.
			if cls == "druid" and pollution >= druid_pollution_limit:
				continue
			mix[cls] = int(mix.get(cls, 0)) + 1
	return mix

func _spawn_hero(cls: String) -> void:
	# Heroes arrive where their kind belongs: a rogue steps out of the
	# tavern, a warrior signs on at the training hall, a paladin at the
	# shrine. The attraction roll guarantees the hall exists by now.
	var hall := _pick_hall(cls)
	var a = AgentC.new()
	a.setup(self, "hero", hall)
	a.hero_class = cls
	a.max_hp = int(hero_classes[cls].hp)
	a.hp = a.max_hp
	a.home = hall
	match cls:
		"rogue", "ranger":
			a.speed = 3.0
		"warrior":
			a.speed = 1.9
		"paladin":
			a.speed = 1.6
		"druid":
			a.speed = 1.8
		"dwarf":
			a.speed = 1.7
		"wizard":
			a.speed = 2.0
		"barbarian":
			a.speed = 1.5
		"necromancer":
			a.speed = 1.7
		_:
			a.speed = 1.8
	a.assign(a.home, AgentC.RECRUIT)
	agents.append(a)
	heroes_spawned += 1
	_challenge_progress("heroes", 1)
	var origin := "keep"
	if buildings.has(hall):
		origin = String(buildings[hall].kind).replace("_", " ")
	last_event = "A %s strides out of the %s" \
		% [hero_classes[cls].title, origin]

func _pick_hall(cls: String) -> Vector2i:
	# A random complete hall that attracts the class; the keep is the
	# fallback of last resort.
	var pool := []
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.complete and _class_attracted_to(cls, b.kind):
			pool.append(p)
	if pool.is_empty():
		return keep_pos
	return pool[rng.randi_range(0, pool.size() - 1)]

func _count_kind(kind: String) -> int:
	var n := 0
	for a in agents:
		if a.kind != kind:
			continue
		if kind == "hero" and not a.kingdom_owned:
			continue
		n += 1
	return n

func _count_complete(kind: String) -> int:
	var n := 0
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.kind == kind and b.complete:
			n += 1
	return n

func _nearest_forge_with_gear(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in buildings:
		var b: Dictionary = buildings[p]
		if b.kind != "blacksmith" or not b.complete or int(b.get("gear", 0)) <= 0:
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _nearest_den(from: Vector2i) -> Vector2i:
	# Smite targets are dens of evil, not rabbit burrows.
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in dens:
		if not is_hostile_den(p):
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _nearest_known_den(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in _dens_known_to_realm():
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _nearest_pile(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in loot_piles:
		if not explored_at(p):
			continue
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _travel_distance(from: Vector2i, to: Vector2i) -> float:
	return sqrt(Vector2(from).distance_squared_to(Vector2(to)))

func _den_bounty_difficulty(p: Vector2i, from: Vector2i) -> float:
	# Long roads and strong lairs make a purse costlier to claim.
	var hp := float(dens.get(p, {}).get("hp", den_hp))
	return 1.0 + _travel_distance(from, p) / bounty_distance_scale \
		+ hp / bounty_hp_scale

func _explore_bounty_difficulty(p: Vector2i, from: Vector2i) -> float:
	return 1.0 + _travel_distance(from, p) / explore_distance_scale

func _bounty_appeal(p: Vector2i, from: Vector2i) -> float:
	if not bounties.has(p):
		return 0.0
	return float(bounties[p].reward) / _den_bounty_difficulty(p, from)

func _explore_bounty_appeal(p: Vector2i, from: Vector2i) -> float:
	if not explore_bounties.has(p):
		return 0.0
	return float(explore_bounties[p].reward) \
		/ _explore_bounty_difficulty(p, from)

func _best_explore_bounty(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_appeal := -INF
	var best_d := INF
	for p in explore_bounties:
		var appeal := _explore_bounty_appeal(p, from)
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if appeal > best_appeal or (is_equal_approx(appeal, best_appeal) and d < best_d):
			best_appeal = appeal
			best_d = d
			best = p
	return best

func _best_bounty(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_appeal := -INF
	var best_d := INF
	for p in bounties:
		var appeal := _bounty_appeal(p, from)
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if appeal > best_appeal or (is_equal_approx(appeal, best_appeal) and d < best_d):
			best_appeal = appeal
			best_d = d
			best = p
	return best

func hero_rest_spot(h) -> Vector2i:
	# A hero turns in at the nearest warm hearth: the tavern, or the
	# herbalist grove when its herbs promise a quieter recovery.
	var here: Vector2i = h.tile()
	var tavern := _nearest_complete("tavern", here)
	var grove := _nearest_complete("herbalist_grove", here)
	if tavern.x < 0:
		return grove if grove.x >= 0 else keep_pos
	if grove.x < 0:
		return tavern
	if Vector2(grove).distance_squared_to(Vector2(here)) \
			< Vector2(tavern).distance_squared_to(Vector2(here)):
		return grove
	return tavern

func hero_goal_scores(h) -> Dictionary:
	# The heart of indirect control: pure, table-driven incentive scoring.
	# Personality weights from the content row decide what this hero cares
	# about; the world decides what is actually available — and the fog
	# decides what the hero has heard of. Dens and loot in uncharted land
	# simply do not exist as options yet.
	var w: Dictionary = hero_classes[h.hero_class].weights
	var scores := {}
	if h.pouch >= hero_purse_target and _count_complete("market") > 0:
		scores["shop"] = 10 + int(w.treasure)
	# Forged gear beats a heavier purse for anyone who expects a fight.
	# Wizards hoard scrolls and pay sages instead; the forge is not for them.
	if h.hero_class != "wizard" and h.pouch >= gear_cost \
			and h.gear < hero_gear_max \
			and _nearest_forge_with_gear(h.tile()).x >= 0:
		scores["gear"] = 12 + int(w.get("smite_evil", 0))
	if h.fatigue >= hero_fatigue_max:
		scores["rest"] = 12 + h.fatigue
	if not bounties.is_empty() and int(w.bounty) > 0:
		# Bounties fly only over dens the player could see, so they are
		# charted by construction.
		# A bounty's pull is its reward discounted by the trip and the
		# fight it buys: a far lair or a tough den costs more to claim, so
		# the same purse tempts less. Personality still decides whether the
		# hero cares at all, and the reward term keeps a rich flag pulling
		# harder than a poor one.
		var best_bounty_den := _best_bounty(h.tile())
		var bounty_appeal := _bounty_appeal(best_bounty_den, h.tile())
		scores["bounty"] = int(w.bounty) \
			+ int(bounty_appeal / 2.0) \
			+ _mead_morale_bonus()
	var explore_bounty_spot := _best_explore_bounty(h.tile())
	if explore_bounty_spot.x >= 0:
		var explore_appeal := _explore_bounty_appeal(explore_bounty_spot, h.tile())
		scores["explore_bounty"] = int(w.get("explore", 0)) \
			+ int(explore_appeal / 4.0)
	var known_dens := _dens_known_to_realm()
	if int(w.smite_evil) > 0 and not known_dens.is_empty():
		var top := 1
		for p in known_dens:
			top = maxi(top, int(dens[p].level))
		scores["smite"] = int(w.smite_evil) + top
	# protect_wilderness: druids care about the land, and the more of it
	# the realm has stripped, the harder the pull.
	if int(w.get("protect", 0)) > 0:
		var wilds := _wilds_known_to_realm()
		if not wilds.is_empty():
			scores["protect"] = int(w.protect) + mini(pollution, 10)
	var known_piles := _piles_known_to_realm()
	if int(w.treasure) > 0 and not known_piles.is_empty():
		var best_gold := 0
		for p in known_piles:
			best_gold = maxi(best_gold, int(loot_piles[p]))
		# A pile is certain gold; a bounty means a fight first. Risk-adjusted,
		# free coin on the ground scores a good deal higher.
		scores["treasure"] = int(w.treasure) * 2 + int(best_gold / 4.0)
	# Leisure: hunting warrens, prayer, tavern evenings — the idle hours
	# that keep heroes from marching like clockwork. Each only exists when
	# the realm actually offers it, ventures always outrank them, and the
	# chase itself is for fresh legs: a hero grows tired of hunting long
	# before the warren runs dry, leaving the game to the wolves. A recent
	# round of leisure dulls the appetite (halved score, so quarter weight
	# in the draw) but never locks the door — rotation comes from the
	# odds, not from gates.
	var known_warrens := _warrens_known_to_realm()
	var leisure_damp := 2 if h.leisure_left > 0 else 1
	if int(w.get("hunt", 0)) > 0 and not known_warrens.is_empty() \
			and h.fatigue <= 2:
		var best_game := 0
		for p in known_warrens:
			best_game = maxi(best_game, int(dens[p].food))
		scores["hunt"] = (int(w.hunt) + int(best_game / 4.0)) / leisure_damp
	if int(w.get("pray", 0)) > 0 and _count_complete("shrine") > 0 \
			and h.fatigue >= 2:
		# Prayer is for the weary: a fresh paladin has evil to smite.
		scores["pray"] = int(w.pray) * 2
	if int(w.get("carouse", 0)) > 0 and taverns > 0 \
			and h.fatigue < hero_fatigue_max:
		# Ale and dice scale with the purse: a hero with plunder to burn
		# leans hard toward the tavern; a broke one mostly stays home.
		# (The market still outranks it while the purse is worth banking.)
		scores["carouse"] = (int(w.carouse) + rng.randi_range(0, 1)
			+ mini(int(h.pouch), 40) / 4) / leisure_damp
	if int(w.assist) > 0 and (_nearest_free_site(h.tile()).x >= 0 \
			or _nearest_free_terrain(h.tile()).x >= 0):
		scores["assist"] = int(w.assist)
	# Unknown land beats idle strolling: with no venture on the books, a
	# hero heads for the frontier about half the time (a coin-flip against
	# patrolling, broken toward exploring on the tie).
	if _hero_frontier_target(h).x >= 0:
		scores["explore"] = 1 + rng.randi_range(0, 1) \
			+ int(w.get("explore", 0))
	# Over the realm's means, and already warned: leaving is now one of the
	# hero's own options. The pull grows with the overage, but the weighted
	# draw still leaves room for one last venture.
	if _hero_over_cap_warnings_left <= 0:
		var over: int = _count_kind("hero") - hero_cap()
		if over > 0 and _leave_target(h.tile()).x >= 0:
			scores["leave"] = 4 + mini(over, 4) * 2 + rng.randi_range(0, 2)
	scores["patrol"] = 1
	return scores

func _leave_target(from: Vector2i) -> Vector2i:
	# A departing hero heads for the nearest reachable rim of the map, where
	# the road runs on to whatever realm will have them.
	var rims := []
	for y in world.size_y:
		for x in world.size_x:
			if x > 3 and x < world.size_x - 4 \
					and y > 3 and y < world.size_y - 4:
				continue
			var p := Vector2i(x, y)
			if _open_ground(p):
				rims.append(p)
	rims.sort_custom(func(a, b):
		return Vector2(a).distance_squared_to(Vector2(from)) \
			< Vector2(b).distance_squared_to(Vector2(from)))
	for p in rims:
		if p == from or not find_path(from, p).is_empty():
			return p
	return Vector2i(-1, -1)

func _dens_known_to_realm() -> Array:
	# Hostile dens the realm has actually charted — everything else is
	# rumor, and wild beasts are no smiting matter anyway.
	var known := []
	for p in dens:
		if is_hostile_den(p) and explored_at(p):
			known.append(p)
	return known

func _warrens_known_to_realm() -> Array:
	# Hunt grounds: charted warrens that still hold game.
	var known := []
	for p in dens:
		if dens[p].get("kind", "") == "rabbit_warren" \
				and int(dens[p].food) > 0 and explored_at(p):
			known.append(p)
	return known

func _nearest_known_warren(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in _warrens_known_to_realm():
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _wilds_known_to_realm() -> Array:
	# The wilds a druid would tend: charted lairs of the wilders and the
	# marshfolk, whatever their kind.
	var known := []
	for p in dens:
		if is_hostile_den(p):
			continue
		var faction: String = DEN_KINDS[dens[p].get("kind", "goblin_den")].faction
		if faction != "wilders" and faction != "swampfolk":
			continue
		if explored_at(p):
			known.append(p)
	return known

func _nearest_known_wild(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for p in _wilds_known_to_realm():
		var d := Vector2(p).distance_squared_to(Vector2(from))
		if d < best_d:
			best_d = d
			best = p
	return best

func _piles_known_to_realm() -> Array:
	var known := []
	for p in loot_piles:
		if explored_at(p):
			known.append(p)
	return known

func _explore_bounty_target(from: Vector2i) -> Vector2i:
	# A posted explore flag is its own venture now, distinct from wandering
	# the uncharted frontier.
	return _best_explore_bounty(from)

func _explore_frontier_target(from: Vector2i, depth_cap := -1) -> Vector2i:
	# Greedy frontier pick: flood outward and take the nearest uncharted
	# walkable tile. A local flood is enough — heroes need a piece of the
	# frontier to wander toward, not a proof that some far corner is
	# reachable. The depth cap also stops a hero in a fully charted pocket
	# from flooding the realm on every decision.
	if not fog_enabled:
		return Vector2i(-1, -1)
	if uncharted_open.is_empty():
		return Vector2i(-1, -1)
	var max_depth := maxi(1, depth_cap if depth_cap > 0 \
		else int(hero_search_radius))
	var prev := {from: from}
	var depth := {from: 0}
	var queue: Array = [from]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var next_depth: int = int(depth[cur]) + 1
		if next_depth > max_depth:
			continue
		for d in world.DIRS_ALL:
			var n: Vector2i = cur + d
			if not world.in_bounds(n) or prev.has(n):
				continue
			if not _open_ground(n):
				continue
			# Diagonal moves must not squeeze between two blocked tiles.
			if d.x != 0 and d.y != 0:
				if not _open_ground(cur + Vector2i(d.x, 0)) \
						or not _open_ground(cur + Vector2i(0, d.y)):
					continue
			prev[n] = cur
			depth[n] = next_depth
			# BFS order means the first uncharted tile found is the
			# shortest walk from here.
			if explored[n.y * world.size_x + n.x] == 0:
				return n
			queue.append(n)
	return Vector2i(-1, -1)

func _hero_frontier_target(h) -> Vector2i:
	# Rangers scan a wider neighbourhood for a frontier, but they still take
	# the nearest one: greedy beats a forced cross-map march.
	var cap: int = ranger_search_radius if h.hero_class == "ranger" \
		else hero_search_radius
	var spot := _explore_frontier_target(h.tile(), cap)
	if spot.x >= 0:
		return spot
	# Even a wide local read can come up empty in a heavily charted pocket;
	# a ranger still knows the wilds lie somewhere beyond it.
	if h.hero_class == "ranger":
		return _explore_frontier_target(h.tile(),
			world.size_x + world.size_y)
	return spot

func _explore_target(from: Vector2i) -> Vector2i:
	# Back-compat: a posted flag still outranks the frontier for callers that
	# do not distinguish the two ventures.
	var bounty_spot := _explore_bounty_target(from)
	if bounty_spot.x >= 0:
		return bounty_spot
	return _explore_frontier_target(from)

func _best_hero_goal(scores: Dictionary) -> String:
	# Deterministic pick: highest score wins, ties break toward the fixed
	# priority order. Used by tests (and any UI that wants to show a
	# hero's favored pursuit); live decisions draw by weight instead.
	var best := "patrol"
	var best_v := -1
	for g in HERO_GOAL_PRIORITY:
		if scores.has(g) and int(scores[g]) > best_v:
			best_v = int(scores[g])
			best = g
	return best

func _pick_hero_goal(h, scores: Dictionary) -> String:
	# Overriding priorities come first: safety. An exhausted hero turns
	# in, whatever the dice say. Self-defense needs no goal at all —
	# heroes reflexively fight anything hostile in reach, outside this
	# choice. Everything else is a weighted draw over what the realm
	# offers: favored pursuits are usually taken, but every action on
	# the table keeps a chance — heroes have moods, not gears. Scores
	# square into weights so a fat bounty or a full purse really pulls,
	# while idle options still surface now and then.
	if scores.has("rest") and h.fatigue >= hero_fatigue_max:
		return "rest"
	var total := 0
	var seed := 0
	if h != null:
		seed = int(h.get_instance_id())
	var weights := {}
	var i := 0
	for g in scores:
		# A per-hero nudge (deterministic by identity, no RNG consumed) keeps
		# identical neighbours from making the identical draw every time.
		# Bounties grow linearly so a posted flag pulls hard without becoming
		# an automatic choice; everything else keeps the squared pull.
		var base: int = int(scores[g])
		# All pursuits grow linearly now: no squared amplification.
		var w: int = base + (abs(seed + i * 37) % 3)
		weights[g] = w
		total += w
		i += 1
	if total <= 0:
		return "patrol"
	var roll := rng.randi_range(1, total)
	for g in scores:
		roll -= int(weights[g])
		if roll <= 0:
			return g
	return "patrol"

func _hero_aggro_tick() -> void:
	# Heroes pick fights on their own initiative: any enemy they can see in
	# the vicinity yanks them off patrols, leisure and errands. Only
	# overriding needs hold them back — a fleeing hero is too hurt, an
	# exhausted one must rest, and one inside a building (tavern, market)
	# misses the alarm. Reflexive adjacency combat runs in _combat_step
	# regardless, and a siege stays committed rather than chasing strays.
	var hostiles := []
	for e in agents:
		if _is_hostile_agent(e) and e.hp > 0 and not _removals.has(e) \
				and e.inside.x < 0:
			hostiles.append(e)
	for a in agents:
		if a.kind != "hero" or not a.kingdom_owned:
			continue
		if a.inside.x >= 0:
			continue
		if a.state == AgentC.FLEEING or a.fighting:
			continue
		if a.fatigue >= hero_fatigue_max:
			continue
		if a.purpose == AgentC.REST or a.purpose == AgentC.SHOP:
			continue
		if a.purpose == AgentC.INTERCEPT or a.purpose == AgentC.ASSAULT:
			continue
		if a.hp <= a.flee_threshold():
			continue
		var foe = _nearest_visible_foe(a, hostiles)
		if foe == null:
			continue
		a.chase(foe)
		# The hero's standing venture is kept: once the fight is over they
		# pick the same goal back up rather than forgetting it.
		a.decision_left = 0

func _nearest_visible_foe(h, hostiles: Array):
	var best = null
	var best_d := INF
	for e in hostiles:
		if e.inside.x >= 0:
			continue
		if not explored_at(e.tile()):
			continue # no line of sight through the fog
		var d: float = Vector2(h.tile()).distance_to(Vector2(e.tile()))
		if d >= best_d or d > hero_alarm_radius:
			continue
		if d > hero_aggro_radius:
			# Only an alarm — a foe at work on a building — carries this far.
			if not _foe_raiding(e):
				continue
		best = e
		best_d = d
	# One local path query for the chosen foe: a chase we cannot walk is no
	# chase, and a speculative chase beyond alarm range is not worth a flood.
	if best == null \
			or find_path(h.tile(), best.tile(), int(ceil(hero_alarm_radius))).is_empty():
		return null
	return best

func _foe_raiding(e) -> bool:
	# A raider at work, or any foe standing on a building's doorstep, is
	# an alarm the whole neighborhood hears. Only the eight neighbouring
	# tiles matter, so this stays cheap no matter how many houses exist.
	if e.purpose == AgentC.RAID:
		return true
	var here: Vector2i = e.tile()
	for d in world.DIRS_ALL:
		if building_origin_at(here + d).x >= 0:
			return true
	return false

func _assign_heroes() -> void:
	for a in agents:
		if a.kind != "hero" or not a.kingdom_owned:
			continue
		# A venture can be invalidated while underway (a bounty is claimed,
		# a loot pile is taken, a frontier tile is charted by someone else).
		# Drop it and re-decide instead of finishing a stale trip.
		if a.state == AgentC.TO_TARGET and a.goal != "" \
				and a.purpose != AgentC.INTERCEPT \
				and not _hero_goal_valid(a):
			a.state = AgentC.IDLE
			a.purpose = ""
			a.goal = ""
			a.goal_target = Vector2i(-1, -1)
			a.path = []
			a.decision_left = 0
		_hero_level_check(a)
		if a.hero_class == "druid" and pollution >= druid_pollution_limit:
			# The realm has despoiled too much of the land; the druid
			# abandons it rather than serve the defilers.
			_druid_depart(a)
			continue
		if a.leisure_left > 0:
			a.leisure_left -= 1
		if a.state != AgentC.IDLE or a.fighting:
			continue
		# A scout who just charted a frontier tile may press on into the
		# next patch of wilds instead of pausing to choose again. This
		# comes before the idle beat so ranging reads as one long run.
		if a.goal_done and a.goal == "explore" \
				and rng.randf() < hero_explore_continue_chance \
				and _hero_continue_explore(a):
			continue
		if a.decision_left > 0:
			a.decision_left -= 1
			continue
		# A hero who was pulled off a venture (a fight, say) returns to it
		# rather than rolling a brand-new goal the moment they are free.
		var previous: String = a.goal
		if _hero_resume(a):
			continue
		_hero_decide(a, previous if a.goal.is_empty() else "")

func _hero_finish(h) -> void:
	# The goal's work is done: mark it and give the hero a short idle beat
	# before the next decision instead of chaining activities back to back.
	h.goal_done = true
	h.decision_left = rng.randi_range(hero_idle_min, hero_idle_max)

func _hero_continue_explore(h) -> bool:
	var spot := _hero_frontier_target(h)
	if spot.x < 0:
		return false
	h.goal_done = false
	h.goal_target = spot
	h.decision_left = 0
	h.assign(spot, AgentC.EXPLORE)
	return true

func _hero_goal_valid(h) -> bool:
	# Whether the hero's standing goal still has work in it. Completion and
	# removal both read as invalid, so the next decision is a fresh draw.
	if h == null or h.goal == "" or h.goal_done:
		return false
	var t: Vector2i = h.goal_target
	match h.goal:
		"bounty":
			return bounties.has(t) and dens.has(t)
		"smite":
			return dens.has(t) and is_hostile_den(t) and explored_at(t)
		"explore_bounty":
			return explore_bounties.has(t)
		"explore":
			# Once committed, the trip is the lesson. The hero's own eyes
			# chart the frontier tile as they close in, so treating a
			# newly-charted target as a stale goal would cancel nearly
			# every ranging before it paid out. Let them arrive and finish.
			return t.x >= 0
		"treasure":
			return loot_piles.has(t) and explored_at(t)
		"hunt":
			return h.fatigue <= 2 and dens.has(t) \
				and dens[t].get("kind", "") == "rabbit_warren" \
				and int(dens[t].food) > 0
		"protect":
			return dens.has(t) and not is_hostile_den(t)
		"pray":
			return h.fatigue >= 2 and _count_complete("shrine") > 0
		"carouse":
			return h.fatigue < hero_fatigue_max and taverns > 0
		"shop":
			return h.pouch >= hero_purse_target \
				and _count_complete("market") > 0
		"gear":
			return h.pouch >= gear_cost and h.gear < hero_gear_max \
				and _nearest_forge_with_gear(h.tile()).x >= 0
		"rest":
			return h.fatigue >= hero_fatigue_max
		"assist":
			return (buildings.has(t) and not buildings[t].complete) \
				or terrain_works.has(t)
		"leave":
			return true
	return false

func _hero_resume(h) -> bool:
	# Re-pin a still-valid goal to its original target without consuming a
	# fresh draw. Patrol and other idle strolling is deliberately not
	# resumed: with nothing to finish, the hero may as well choose anew.
	# Overriding needs still win: a hero who is spent or badly hurt turns
	# in to rest before marching out again.
	if h.fatigue >= hero_fatigue_max or h.hp <= h.flee_threshold():
		return false
	if not _hero_goal_valid(h):
		return false
	var from: Vector2i = h.tile()
	h.goal_done = false
	h.decision_left = 0
	var resumed := false
	match h.goal:
		"bounty", "smite":
			h.quest_den = h.goal_target
			resumed = h.assign(den_assault_tile(h.goal_target, from, h), AgentC.ASSAULT)
		"explore", "explore_bounty":
			resumed = h.assign(h.goal_target, AgentC.EXPLORE)
		"treasure":
			resumed = h.assign(h.goal_target, AgentC.TREASURE)
		"hunt":
			resumed = h.assign(h.goal_target, AgentC.HUNT)
		"protect":
			resumed = h.assign(h.goal_target, AgentC.PROTECT)
		"pray":
			resumed = h.assign(h.goal_target, AgentC.PRAY)
		"carouse":
			resumed = h.assign(h.goal_target, AgentC.CAROUSE)
		"shop":
			resumed = h.assign(h.goal_target, AgentC.SHOP)
		"gear":
			resumed = h.assign(h.goal_target, AgentC.GEAR)
		"rest":
			resumed = h.assign(h.goal_target, AgentC.REST)
		"assist":
			resumed = h.assign(h.goal_target, AgentC.ASSIST)
		"leave":
			resumed = h.assign(h.goal_target, AgentC.LEAVE)
		_:
			return false
	if not resumed:
		# An existing target can still be unreachable. Don't keep reserving
		# the hero's decision on a route that could not be assigned.
		_clear_hero_goal(h)
	return resumed

func _clear_hero_goal(h) -> void:
	h.goal = ""
	h.goal_target = Vector2i(-1, -1)
	h.quest_den = Vector2i.ZERO

func _hero_decide(h, failed_goal := "") -> void:
	var origin: Vector2i = h.tile()
	var from: Vector2i = origin
	if world != null:
		var seed := int(h.get_instance_id())
		var offsets := [Vector2i(-2, -1), Vector2i(-1, 2), Vector2i(2, -2),
			Vector2i(1, 1), Vector2i(-2, 2), Vector2i(2, 1)]
		var start: int = abs(seed) % offsets.size()
		for i in offsets.size():
			var cand: Vector2i = origin + offsets[(start + i) % offsets.size()]
			if world.in_bounds(cand) and _open_ground(cand):
				from = cand
				break
	var scores := hero_goal_scores(h)
	scores.erase(failed_goal)
	while not scores.is_empty():
		var goal := _pick_hero_goal(h, scores)
		if not scores.has(goal):
			break
		_start_hero_goal(h, goal, from)
		if h.state == AgentC.TO_TARGET:
			return
		scores.erase(goal)
	_clear_hero_goal(h)

func _start_hero_goal(h, goal: String, from: Vector2i) -> void:
	h.goal = goal
	h.goal_done = false
	h.decision_left = 0
	match goal:
		"leave":
			h.leave_reason = "restless"
			h.assign(_leave_target(from), AgentC.LEAVE)
		"gear":
			h.assign(_nearest_forge_with_gear(from), AgentC.GEAR)
		"shop":
			h.assign(_nearest_complete("market", from), AgentC.SHOP)
		"rest":
			if not h.assign(hero_rest_spot(h), AgentC.REST):
				h.assign(keep_pos, AgentC.REST)
		"smite":
			var den := _nearest_known_den(from)
			h.quest_den = den
			h.assign(den_assault_tile(den, from, h), AgentC.ASSAULT)
		"bounty":
			var den := _best_bounty(from)
			h.quest_den = den
			h.assign(den_assault_tile(den, from, h), AgentC.ASSAULT)
		"treasure":
			h.assign(_nearest_pile(from), AgentC.TREASURE)
		"protect":
			h.assign(_nearest_known_wild(from), AgentC.PROTECT)
		"hunt":
			h.assign(_nearest_known_warren(from), AgentC.HUNT)
		"pray":
			h.assign(_nearest_complete("shrine", from), AgentC.PRAY)
		"carouse":
			h.assign(_nearest_complete("tavern", from), AgentC.CAROUSE)
		"explore":
			h.assign(_hero_frontier_target(h), AgentC.EXPLORE)
		"explore_bounty":
			h.assign(_explore_bounty_target(from), AgentC.EXPLORE)
		"assist":
			var site := _nearest_free_site(from)
			h.assign(site if site.x >= 0 else _nearest_free_terrain(from),
				AgentC.ASSIST)
		_:
			h.assign(_wilds_spot(keep_pos, 5, from), AgentC.WANDER)
	# Pin the destination so a later interruption can resume this venture.
	if goal == "bounty" or goal == "smite":
		h.goal_target = h.quest_den
	else:
		h.goal_target = h.target

func hero_count() -> int:
	var n := 0
	for a in agents:
		if a.kind == "hero" and a.kingdom_owned and not _removals.has(a):
			n += 1
	return n

func hero_roster() -> Array:
	# Only heroes still in the realm's service; a dismissed hero is on the
	# road out and belongs in the recent-history list instead.
	var roster := []
	for a in agents:
		if a.kind == "hero" and a.kingdom_owned and not _removals.has(a):
			roster.append(a)
	return roster

func _record_hero_history(h, cause: String) -> void:
	if h.history_recorded:
		return
	h.history_recorded = true
	hero_history.push_front({
		"class": h.hero_class,
		"level": h.level,
		"tick": tick,
		"cause": cause,
	})
	while hero_history.size() > hero_history_max:
		hero_history.pop_back()

func dismiss_hero(h) -> bool:
	# Player-directed departure, using the same road out as an over-cap hero.
	if h == null or not agents.has(h) or h.kind != "hero" \
			or not h.kingdom_owned or _removals.has(h):
		return false
	# The crown's leash is cut at once, not when the hero reaches the rim.
	# A dismissed hero no longer scouts, fights, counts against the cap, or
	# answers the realm's plans; they simply walk off as an unowned wanderer.
	h.kingdom_owned = false
	h.leave_reason = "dismissed"
	_record_hero_history(h, "dismissed")
	var target := _leave_target(h.tile())
	h.fighting = false
	h.target_agent = null
	h.decision_left = 0
	if target.x < 0:
		hero_leave(h)
		return true
	h.goal = "leave"
	h.purpose = AgentC.LEAVE
	h.target = target
	h.state = AgentC.TO_TARGET
	h.path = path_for(h, target)
	if h.path.is_empty():
		hero_leave(h)
	else:
		last_event = "The %s is dismissed from the realm" \
			% hero_classes[h.hero_class].title
	return true

func hero_leave(h) -> void:
	# A hero who has had enough simply walks out; the realm keeps no leash.
	if _removals.has(h):
		return
	var cause: String = h.leave_reason if h.leave_reason != "" else "left"
	_record_hero_history(h, cause)
	_removals.append(h)
	heroes_departed += 1
	last_event = "The %s leaves the realm" % hero_classes[h.hero_class].title

func _druid_depart(h) -> void:
	if _removals.has(h):
		return
	_record_hero_history(h, "defiled")
	_removals.append(h)
	druids_departed += 1
	heroes_departed += 1
	last_event = "A druid turns away from the defiled realm"

func _hero_xp_to_next(level: int) -> int:
	# Linear step with a gentle exponential tail: level 1 is cheap, and each
	# further level asks a little more than the last beyond the linear share.
	return int(round(hero_xp_per_level * level * pow(hero_xp_growth, level - 1)))

func _hero_level_check(h) -> void:
	while h.xp >= _hero_xp_to_next(h.level):
		h.xp -= _hero_xp_to_next(h.level)
		h.level += 1
		h.max_hp += 2
		# A level grants the same modest gain to current health; it does
		# not wipe away old wounds. A hurt hero stays hurt and must still
		# rest or pray to recover.
		h.hp = mini(h.hp + 2, h.max_hp)
		if h.state == AgentC.FLEEING and h.hp >= h.max_hp:
			# If something did restore a retreating hero to full health,
			# there are no wounds left to lick: end the retreat and let
			# the next decision stand (exhaustion still sends them to
			# rest).
			h.state = AgentC.IDLE
			h.purpose = ""
			h.path = []
			h.fighting = false
			h.decision_left = 0
		last_event = "%s rises to level %d" % [hero_classes[h.hero_class].title, h.level]

func _hero_gain_xp(h, n: int) -> void:
	h.xp += n
	_hero_level_check(h)

func hero_activity_xp(h, activity: String) -> int:
	# M7.2: a venture well done is its own lesson, but a hero only learns a
	# full lesson from their primary pursuit. Dabbling elsewhere still
	# teaches something — a quarter as much — so heroes grow along the path
	# their personality already favors. Combat XP is handled separately.
	var gained: int = int(hero_activity_xp_rewards.get(activity, 0))
	var overrides: Dictionary = HERO_ACTIVITY_XP_OVERRIDES.get(h.hero_class, {})
	if overrides.has(activity):
		gained = int(overrides[activity])
	if gained <= 0:
		return 0
	if String(HERO_CORE_ACTIVITY.get(h.hero_class, "")) != activity:
		gained = int(round(gained * hero_off_primary_xp))
	_hero_gain_xp(h, gained)
	return gained

func hero_explore(h) -> void:
	# Arriving at an explore flag pays the hero who made the journey.
	if h.tile() == h.target and explore_bounties.has(h.target):
		var reward: int = int(explore_bounties[h.target].reward)
		explore_bounties.erase(h.target)
		h.pouch += reward
		explore_bounties_paid += reward
		last_event = "The %s charts the bounty ground and claims the purse!" \
			% hero_classes[h.hero_class].title
	hero_activity_xp(h, "explore")
	_hero_finish(h)

func hero_buy_gear(h) -> void:
	# The forge's stock is real: a hero with coin and a free hand takes one
	# point of gear off the rack. The sale returns coin to the realm, and
	# every gear point makes the hero hit harder in melee.
	var p: Vector2i = h.target
	var b: Dictionary = buildings.get(p, {})
	if b.is_empty() or b.kind != "blacksmith" or not b.complete:
		return
	if int(b.get("gear", 0)) <= 0 or h.gear >= hero_gear_max \
			or h.pouch < gear_cost:
		return
	b.gear = int(b.gear) - 1
	h.gear += 1
	h.pouch -= gear_cost
	_credit_gold(gear_cost)
	gear_sales += gear_cost
	h.fatigue += 1
	_hero_finish(h)
	last_event = "The %s buys forged gear" % hero_classes[h.hero_class].title

func hero_shop(h) -> void:
	# Heroes bank their plunder at the market; the realm profits from
	# the trade. Loot in the pockets is what makes heroes come at all.
	if h.pouch > 0:
		_credit_gold(h.pouch)
		market_sales += h.pouch
		h.pouch = 0
		last_event = "The %s spends loot at the market" % hero_classes[h.hero_class].title
	h.fatigue += 1
	_hero_finish(h)

func hero_rest(h) -> void:
	h.fatigue = 0
	h.hp = h.max_hp
	_hero_finish(h)

func hero_pray(h) -> void:
	# Candlelight and quiet: prayer eases a weary hero, and mends a
	# little of what the wilds took.
	h.fatigue = maxi(0, h.fatigue - 2)
	h.hp = mini(h.hp + 1, h.max_hp)
	_hero_finish(h)

func hero_carouse(h) -> void:
	# An evening of ale and dice: cheaper than rest, dearer than pride.
	# The coin spent ends up in the tavern's till for the collector. A
	# night at the tables is also a lesson in reading people — and luck.
	h.fatigue = maxi(0, h.fatigue - 1)
	h.hp = mini(h.hp + 1, h.max_hp)
	h.leisure_left = hero_leisure_cooldown
	var b: Dictionary = buildings.get(h.target, {})
	if b.get("kind", "") == "tavern" and b.get("complete", false):
		var row: Dictionary = build_tax["tavern"]
		b.tax = mini(int(b.tax) + 1, int(row.cap))
		hero_activity_xp(h, "carouse")
	_hero_finish(h)

func hero_protect(h) -> void:
	# The druid walks to a wild lair and tends it: a little food in its
	# larder, a little breathing room for the land.
	var den: Dictionary = dens.get(h.target, {})
	if not den.is_empty() and not is_hostile_den(h.target):
		den.food = mini(int(den.food) + 1, prey_food_cap)
		wilderness_tended += 1
		if rng.randi_range(0, 2) == 0:
			last_event = "A druid tends the wilds"
		hero_activity_xp(h, "protect")
	h.fatigue += 1
	h.leisure_left = hero_leisure_cooldown
	_hero_finish(h)

func hero_hunt(h) -> void:
	# A spot of hunting: the warren's larder loses a hare or two, and the
	# hunter comes back a touch more seasoned. Thin the warrens too hard
	# and the wolves start eyeing the farms — the ecology keeps score.
	var den: Dictionary = dens.get(h.target, {})
	if not den.is_empty() and DEN_KINDS[den.get("kind", "")].role == "prey":
		den.food = maxi(0, int(den.food) - 2)
		# Hunting thins the lair itself: take down a beast when game is scarce,
		# and clear the den when no animals remain.
		var occupants := []
		for a in agents:
			if a.kind == "creature" and a.home == h.target and not _removals.has(a):
				occupants.append(a)
		if not occupants.is_empty() and (int(den.food) <= 0 or occupants.size() > 1):
			var victim = occupants[rng.randi_range(0, occupants.size() - 1)]
			victim.hp = 0
			if not _removals.has(victim):
				_removals.append(victim)
		if int(den.food) <= 0:
			var any_left := false
			for a in agents:
				if a.kind == "creature" and a.home == h.target and not _removals.has(a):
					any_left = true
					break
			if not any_left:
				_clear_den(h.target)
				last_event = "The %s hunts the %s to ruin" % [hero_classes[h.hero_class].title, DEN_KINDS[den.get("kind", "rabbit_warren")].title.to_lower()]
		hero_activity_xp(h, "hunt")
	h.fatigue += 1
	h.leisure_left = hero_leisure_cooldown
	_hero_finish(h)

func hero_take_loot(h) -> void:
	if loot_piles.has(h.target):
		h.pouch += int(loot_piles[h.target])
		loot_piles.erase(h.target)
		hero_activity_xp(h, "treasure")
		last_event = "The %s pockets the dropped loot" % hero_classes[h.hero_class].title
	h.fatigue += 1
	_hero_finish(h)

func hero_assist(h) -> void:
	# Occasional flavor: a fresh hero with nothing better to score lends a
	# hand at a construction site or a terrain worksite. Never required —
	# assist is the lowest personality weight. Honest work still teaches a
	# careful pair of hands something.
	var worked := false
	if buildings.has(h.target) and not buildings[h.target].complete:
		worked = tick_build(h.target)
	elif terrain_works.has(h.target):
		worked = tick_terrain(h.target)
	if worked or buildings.has(h.target) or terrain_works.has(h.target):
		hero_activity_xp(h, "assist")
	h.fatigue += 1
	_hero_finish(h)

func hero_assault_tick(h) -> void:
	# Den damage flows from the combat step's siege accounting; here the
	# hero only notices the victory and moves on.
	if not dens.has(h.quest_den):
		h.state = AgentC.IDLE
		h.purpose = ""
		h.fatigue += 1
		_hero_finish(h)
		last_event = "The %s's work at the den is done" % hero_classes[h.hero_class].title
		return
	if not _close_on_den(h, h.quest_den):
		h.work_left = 2
		return
	h.work_left = 1

func _is_hostile_agent(a) -> bool:
	if a.kind == "goblin" or a.kind == "bandit" or a.kind == "rat":
		return true
	return a.kind == "undead" and a.undead_side == "hostile"

func _is_defender_agent(a) -> bool:
	if a.kind == "guard":
		return true
	if a.kind == "hero":
		return a.kingdom_owned
	return a.kind == "undead" and a.undead_side == "ally"

func _is_predator_creature(a) -> bool:
	if a.kind != "creature":
		return false
	var row: Dictionary = DEN_KINDS.get(dens.get(a.home, {}).get("kind", ""), {})
	return row.get("role", "") == "predator"

func _creature_prey_target(a, other) -> bool:
	# Predators prey on wildlife, goblins, or people, whichever is closest.
	if not _is_predator_creature(a) or other == a or other.hp <= 0 \
			or _removals.has(other) or other.inside.x >= 0:
		return false
	if other.kind == "creature":
		return other.species != a.species
	if other.kind == "goblin" or other.kind == "bandit":
		return true
	if other.kind == "peasant":
		return other.kingdom_owned
	if other.kind == "hero":
		return other.kingdom_owned
	if other.kind == "guard":
		return true
	return other.kind == "rat"

func _predator_attacks(pred, other) -> bool:
	# A predator only strikes the prey it set out to hunt, or something that
	# just attacked it. Standing near a wolf is not a death sentence.
	if other == pred.last_attacker:
		return true
	if pred.purpose != AgentC.HUNT or pred.target_agent == null:
		return false
	return pred.target_agent == other and _creature_prey_target(pred, other)

func adjacent_foes(a) -> int:
	# Foes that make a fighter hold ground: the realm's defenders hem the
	# wild's raiders in, and every hostile thing hems the defenders in.
	# Predators also lock with whatever they are preying on.
	var n := 0
	if a.inside.x >= 0:
		return n
	var a_hostile := _is_hostile_agent(a)
	var a_defender := _is_defender_agent(a)
	var a_pred := _is_predator_creature(a)
	for other in agents:
		if other == a or other.inside.x >= 0 \
				or not other.adjacent_to(a.tile()):
			continue
		if a_hostile and (_is_defender_agent(other) \
				or (other.kingdom_owned and other.kind == "peasant" \
					and not _committed_to_raid(a)) \
				or other == a.last_attacker):
			n += 1
		elif a_defender and (_is_hostile_agent(other) or _creature_prey_target(other, a) \
				or other == a.last_attacker):
			n += 1
		elif a_pred and _predator_attacks(a, other):
			n += 1
		elif a.kind == "creature" and not a_pred and _creature_prey_target(other, a):
			n += 1
		elif a.kind == "peasant" and a.kingdom_owned and _creature_prey_target(other, a):
			n += 1
	return n

func hero_accuracy(h) -> float:
	return minf(hero_accuracy_max, hero_base_accuracy \
		+ hero_accuracy_per_level * float(h.level - 1))

func hero_melee_damage(h) -> int:
	return hero_base_damage + floori(float(h.level - 1) \
		/ float(hero_damage_level_step)) + int(h.gear)

func guard_accuracy(g) -> float:
	return minf(guard_accuracy_max, guard_base_accuracy \
		+ guard_accuracy_per_level * float(g.level - 1))

func guard_melee_damage(g) -> int:
	return guard_base_damage

func monster_accuracy(m) -> float:
	return minf(monster_accuracy_max, monster_base_accuracy \
		+ monster_accuracy_per_level * float(m.level - 1))

func monster_melee_damage(m) -> int:
	return monster_base_damage

# Aliases for other fighter names.
func goblin_accuracy(m): return monster_accuracy(m)
func goblin_melee_damage(m): return monster_melee_damage(m)
func bandit_accuracy(m): return monster_accuracy(m)
func bandit_melee_damage(m): return monster_melee_damage(m)
func rat_accuracy(m): return monster_accuracy(m)
func rat_melee_damage(m): return monster_melee_damage(m)
func hostile_accuracy(m): return monster_accuracy(m)
func hostile_melee_damage(m): return monster_melee_damage(m)
func enemy_accuracy(m): return monster_accuracy(m)
func enemy_melee_damage(m): return monster_melee_damage(m)
func mob_accuracy(m): return monster_accuracy(m)
func mob_melee_damage(m): return monster_melee_damage(m)
func guard_acc(g): return guard_accuracy(g)
func monster_acc(m): return monster_accuracy(m)

func _combat_feedback(tile: Vector2i, kind: String, amount: int, side: String) -> void:
	combat_feedback.append({"tile": tile, "kind": kind, "amount": amount, "side": side})

func _combat_step() -> void:
	# Each fighter picks a single adjacent enemy and strikes it. Several
	# fighters may gang up on one target, but a blow never spills over onto a
	# second foe. A fighter who drops to the flee threshold breaks for home;
	# anyone at 0 hp is reaped. Heroes roll accuracy and hit for a flat,
	# slowly level-scaled amount.
	combat_feedback.clear()
	var hostiles := []
	var defenders := []
	var predators := []
	for a in agents:
		a.swing_target = Vector2.INF
		if a.hp <= 0 or _removals.has(a) or a.inside.x >= 0:
			continue
		if _is_hostile_agent(a):
			hostiles.append(a)
		elif _is_defender_agent(a):
			defenders.append(a)
		elif _is_predator_creature(a):
			predators.append(a)
	# Spatial bucketing keeps the adjacency checks from becoming O(n^2).
	var by_tile := {}
	for a in agents:
		if a.inside.x >= 0:
			continue
		var t: Vector2i = a.tile()
		if not by_tile.has(t):
			by_tile[t] = []
		by_tile[t].append(a)
	var tiles_for := func (center: Vector2i) -> Array:
		var out := []
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var nt := center + Vector2i(dx, dy)
				if by_tile.has(nt):
					out.append(by_tile[nt])
		return out
	# Resolve every blow together, so a kill mid-step does not rob a later
	# attacker of their swing.
	var pending := {} # target -> {"damage": int, "hitters": Array, "attackers": Array}
	for a in hostiles + defenders + predators:
		var dt: Vector2i = a.tile()
		var a_hostile: bool = _is_hostile_agent(a)
		var a_pred: bool = _is_predator_creature(a)
		var candidates := []
		for bucket in tiles_for.call(dt):
			for other in bucket:
				if other == a or other.hp <= 0 or _removals.has(other) \
						or not a.adjacent_to(other.tile()):
					continue
				if a_hostile:
					# Goblins and other raiders fight back when something
					# (a wolf, say) has just struck them.
					if _is_defender_agent(other) \
							or (other.kingdom_owned and other.kind == "peasant" \
								and not _committed_to_raid(a)) \
							or other == a.last_attacker:
						candidates.append(other)
				elif a_pred:
					# Predators strike only their chosen quarry or whoever
					# attacked them — never whatever merely stands nearby.
					if _predator_attacks(a, other):
						candidates.append(other)
				elif _is_hostile_agent(other) or _creature_prey_target(other, a) \
						or other == a.last_attacker:
					candidates.append(other)
		if candidates.is_empty():
			continue
		if a_hostile or a_pred:
			if a.state != AgentC.FLEEING:
				a.fighting = true
				a.behavior_left = 0
		else:
			a.fighting = true
		# Single target: favour a wounded foe, then the nearest, then a
		# stable tile order so the choice stays deterministic.
		candidates.sort_custom(func(x, y):
			if x.hp != y.hp:
				return x.hp < y.hp
			var dx := Vector2(x.tile()).distance_squared_to(Vector2(dt))
			var dy := Vector2(y.tile()).distance_squared_to(Vector2(dt))
			if dx != dy:
				return dx < dy
			if x.tile().x != y.tile().x:
				return x.tile().x < y.tile().x
			return x.tile().y < y.tile().y)
		var target = candidates[0]
		a.swing_target = target.pos
		var damage := 0
		var hit := false
		if a.kind == "undead" and a.undead_side == "ally":
			damage = 2
			hit = true
		elif a_hostile:
			if rng.randf() < monster_accuracy(a):
				damage = maxi(1, monster_melee_damage(a))
				hit = true
		elif a.kind == "guard":
			if rng.randf() < guard_accuracy(a):
				damage = maxi(1, guard_melee_damage(a))
				hit = true
		elif a_pred:
			damage = maxi(1, monster_melee_damage(a))
			hit = true
		else:
			if rng.randf() < hero_accuracy(a):
				damage = maxi(1, hero_melee_damage(a))
				hit = true
		if not hit:
			_combat_feedback(a.tile(), "miss", 0, "foe" if a_hostile else "realm")
			continue
		var side := "foe" if a_hostile else "realm"
		_combat_feedback(target.tile(), "hit", damage, side)
		if not pending.has(target):
			pending[target] = {"damage": 0, "hitters": [], "attackers": []}
		pending[target].damage = int(pending[target].damage) + damage
		pending[target].attackers.append(a)
		if a.kind == "hero":
			pending[target].hitters.append(a)
	for target in pending:
		var total: int = int(pending[target].damage)
		if total <= 0 or target.hp <= 0:
			continue
		# Remember who hit us so creatures and raiders can strike back even
		# when they did not choose the fight themselves.
		for attacker in pending[target].attackers:
			target.last_attacker = attacker
		var wounded: bool = target.hp > 0
		target.hurt(total)
		if wounded and target.hp <= 0:
			for h in pending[target].hitters:
				_hero_gain_xp(h, 1)
			_predator_claim_kill(target)
	for p in dens.duplicate():
		var den: Dictionary = dens[p]
		if not is_hostile_den(p) and not bounties.has(p):
			continue
		var besiegers := 0
		for bucket in tiles_for.call(p):
			for g in bucket:
				if g.hp <= 0 or _removals.has(g):
					continue
				if g.kind == "guard":
					var siege_guard_dmg: int = guard_melee_damage(g)
					if rng.randf() < guard_accuracy(g):
						besiegers += siege_guard_dmg
						_combat_feedback(p, "hit", siege_guard_dmg, "realm")
					else:
						_combat_feedback(g.tile(), "miss", 0, "realm")
				elif g.kind == "hero" and g.kingdom_owned:
					# Prefer the unit they already swung at if both resolve this tick.
					if not g.swing_target.is_finite():
						g.swing_target = Vector2(p) + Vector2(0.5, 0.5)
					var siege_hero_dmg: int = hero_melee_damage(g)
					if rng.randf() < hero_accuracy(g):
						besiegers += siege_hero_dmg
						_combat_feedback(p, "hit", siege_hero_dmg, "realm")
					else:
						_combat_feedback(g.tile(), "miss", 0, "realm")
				elif g.kind == "undead" and g.undead_side == "ally":
					besiegers += 2
					_combat_feedback(p, "hit", 2, "realm")
		if besiegers > 0:
			den.hp -= besiegers
			if den.hp <= 0:
				_clear_den(p)
	# A goblin that has reached a building attacks it here, after the exchange
	# above: an engaged raider fights the defenders instead of the walls.
	for foe in hostiles:
		if foe.kind != "goblin" or foe.purpose != AgentC.RAID \
				or foe.state != AgentC.ACTING or foe.fighting or foe.hp <= 0:
			continue
		raid_strike(foe.target, foe)

func _clear_den(p: Vector2i) -> void:
	var den: Dictionary = dens[p]
	var title: String = DEN_KINDS[den.get("kind", "goblin_den")].title
	var spoils: int = int(den.gold)
	dens.erase(p)
	dens_cleared += 1
	for a in agents:
		if (a.kind == "goblin" or a.kind == "bandit" or a.kind == "creature") \
				and a.home == p and not _removals.has(a):
			_removals.append(a)
	# The lair's plunder spills out where anyone quick can grab it.
	if spoils > 0:
		var door: Vector2i = den_doorstep(p, keep_pos)
		loot_piles[door] = int(loot_piles.get(door, 0)) + spoils
	var reward := 0
	if bounties.has(p):
		reward = int(bounties[p].reward)
		bounties.erase(p)
	_thaw_separated_feud()
	var claimant = null
	for a in agents:
		if a.kind == "hero" and a.kingdom_owned and a.adjacent_to(p):
			claimant = a
			break
	if claimant != null:
		_hero_gain_xp(claimant, 5)
		dens_cleared_by_heroes += 1
		if reward > 0:
			claimant.pouch += reward
			bounties_paid += reward
			last_event = "The %s clears the %s and claims the bounty!" \
				% [hero_classes[claimant.hero_class].title, title.to_lower()]
		else:
			last_event = "A %s storms the %s and prevails!" \
				% [hero_classes[claimant.hero_class].title, title.to_lower()]
	elif reward > 0:
		last_event = "The den fell to the watch; the bounty goes unclaimed"
	else:
		last_event = "The %s was cleared!" % title.to_lower()
	_challenge_progress("purge", 1, den.get("kind", "goblin_den"))

func _reap() -> void:
	var guard_fell := false
	var peasant_fell := false
	var fallen_hero_class := ""
	for a in agents:
		if a.hp <= 0 and (a.kind == "guard" or a.kind == "goblin" \
				or a.kind == "bandit" or a.kind == "hero" \
				or a.kind == "undead" or a.kind == "rat" \
				or a.kind == "peasant" or a.kind == "creature") \
				and not _removals.has(a):
			_removals.append(a)
			match a.kind:
				"guard":
					guards_fallen += 1
					guard_fell = true
					_record_corpse(a.tile())
				"peasant":
					# The visible workforce stands in for the realm's people;
					# a slain peasant is a person lost from the population.
					peasants_lost += 1
					peasant_fell = true
					pop = maxi(1, pop - 1)
					_record_corpse(a.tile())
				"goblin":
					_record_corpse(a.tile())
				"bandit":
					_record_corpse(a.tile())
					# A cut-down bandit spills what he lifted onto the road.
					if int(a.carrying) > 0:
						loot_piles[a.tile()] = int(loot_piles.get(a.tile(), 0)) \
							+ int(a.carrying)
						a.carrying = 0
				"hero":
					# A fallen hero drops their purse where anyone quick
					# — a rogue, say — can race to it.
					heroes_fallen += 1
					fallen_hero_class = a.hero_class
					_record_hero_history(a, "fallen")
					_record_corpse(a.tile())
					if a.pouch > 0:
						loot_piles[a.tile()] = int(loot_piles.get(a.tile(), 0)) + a.pouch
				"undead":
					if a.undead_side == "ally":
						undead_lost += 1
					else:
						undead_destroyed += 1
				"rat":
					rats_destroyed += 1
				"creature":
					pass
	if guard_fell:
		last_event = "A guard fell in battle!"
	elif fallen_hero_class != "":
		last_event = "A %s has fallen in battle!" % hero_classes[fallen_hero_class].title
	elif peasant_fell:
		last_event = "A peasant was slain by raiders!"
	for x in _removals:
		for a in agents:
			if a.last_attacker == x:
				a.last_attacker = null
		agents.erase(x)
	_removals.clear()

func _record_corpse(p: Vector2i) -> void:
	# The nearest graveyard within its reach takes the body. Corpses feed
	# either the necromancer's servants or the graveyard's unquiet risk.
	var best := Vector2i(-1, -1)
	var best_d := INF
	var reach_sq: int = graveyard_reach * graveyard_reach
	for q in buildings:
		var b: Dictionary = buildings[q]
		if not b.complete or b.kind != "graveyard":
			continue
		var d := Vector2(q).distance_squared_to(Vector2(p))
		if d > reach_sq or d >= best_d:
			continue
		best_d = d
		best = q
	if best.x < 0:
		return
	var grave: Dictionary = buildings[best]
	if int(grave.get("corpses", 0)) >= grave_corpse_cap:
		return
	grave.corpses = int(grave.get("corpses", 0)) + 1
	corpses_buried += 1

func _spawn_guard(guardhouse: Vector2i) -> void:
	var a = AgentC.new()
	a.setup(self, "guard", guardhouse)
	a.home = guardhouse
	agents.append(a)

func _spawn_goblin(den_pos: Vector2i) -> void:
	var a = AgentC.new()
	a.setup(self, "goblin", den_doorstep(den_pos, keep_pos))
	a.home = den_pos
	agents.append(a)
