extends RefCounted

# Save/load for a running realm.
#
# Only simulation state is written. Tuning values are deliberately left out:
# when a save is loaded the caller's current settings are applied first, so a
# save made before a settings change picks up the new rules and every setting
# added in a later build applies automatically. Missing keys fall back to a
# fresh simulation's defaults, which keeps older saves readable as state grows.

const KingdomC = preload("res://scripts/kingdom.gd")
const WorldC = preload("res://scripts/world.gd")
const AgentC = preload("res://scripts/agents.gd")

const SAVE_VERSION := 1
const SAVE_PATH := "user://savegame.cfg"
const LS_KEY := "majesty.savegame.v1"

# World geometry plus the generated tiles. RNG state is stored alongside so a
# loaded realm keeps rolling the same way instead of restarting its sequence.
const WORLD_FIELDS := [
	"map_scale", "base_size_x", "base_size_y",
	"forest_blobs", "forest_blob_size", "swamp_blobs", "swamp_blob_size",
	"mountain_blobs", "mountain_blob_size", "mountain_blob_radius",
	"version",
]

# Simulation state (not tunables from game_settings.gd). Buildings and RNG are
# handled explicitly in build_save_data/restore.
const SIM_FIELDS := [
	"challenge",
	"gold", "pop", "pop_cap", "farms", "houses", "tick",
	"last_event", "event_log", "event_seq", "combat_feedback",
	"keep_pos", "buildings", "food_delivered", "growth_mark", "shortage_mark",
	"deliveries", "tax_collected", "tax_deposited",
	"dens", "den_respawn_rest_left", "dens_spawned", "raids_launched",
	"dens_cleared", "buildings_razed", "buildings_demolished", "repairs_done",
	"peasants_lost", "guards_fallen", "intents_seen",
	"dens_migrated", "dens_starved", "wild_dens_spawned",
	"wild_respawn_rest_left", "hunts_made",
	"tension", "_claim_left", "claims_felt", "_feud_left", "feuds_triggered",
	"kobold_thefts", "gnome_trades", "bandit_mugs", "bandits_spawned",
	"curses_cast", "terrain_works", "tiles_drained", "tiles_cleared",
	"pollution", "wilderness_tended", "druids_departed",
	"_hero_attraction_left", "heroes_spawned", "heroes_fallen",
	"heroes_departed", "hero_history", "_hero_over_cap_warnings_left",
	"_hero_over_cap_warn_in", "dens_cleared_by_heroes", "market_sales",
	"taverns", "markets", "shrines", "gear_forged", "gear_sales",
	"mana_channeled", "mead_brewed", "herbs_grown", "curses_cured",
	"graveyards", "sewers", "corpses_buried", "undead_risen",
	"undead_raised", "undead_lost", "undead_destroyed", "undead_warded",
	"rats_spawned", "rats_destroyed", "food_spoiled", "_plague_left",
	"plague_outbreaks", "tribute_paid",
	"bounties", "bounties_posted", "bounties_paid",
	"explore_bounties", "explore_bounties_posted", "explore_bounties_paid",
	"loot_piles", "explored", "open_tiles", "open_tile_total",
	"open_tiles_explored", "uncharted_open", "tiles_explored",
	"landmarks_spotted", "fog_version",
]

# Agent state; references to other agents are stored separately as indices.
const AGENT_FIELDS := [
	"kind", "kingdom_owned", "pos", "state", "purpose", "target",
	"move_dest", "inside", "initial_pos", "enter_pending", "exit_pending",
	"exit_wait", "inside_acted", "work_left", "carrying", "pouch",
	"round_list", "path", "hp", "max_hp", "home", "speed", "behavior",
	"behavior_left", "fighting", "heal_cd", "loot_kind", "hero_class",
	"goal", "goal_target", "goal_done", "leave_reason", "history_recorded",
	"quest_den", "level", "xp", "fatigue", "decision_left", "gear",
	"fog_tile", "species", "leisure_left", "undead_side", "decay_left",
	"flee_nerve",
]

var path: String = SAVE_PATH
var use_local_storage: bool = true


func _init(p_path: String = SAVE_PATH, p_use_local_storage: bool = true) -> void:
	path = p_path
	use_local_storage = p_use_local_storage


func _copy(v):
	if v is Dictionary:
		return v.duplicate(true)
	if v is Array:
		return v.duplicate(true)
	if v is PackedByteArray:
		return v.duplicate()
	return v


func build_save_data(sim, world) -> Dictionary:
	var world_state := {}
	for key in WORLD_FIELDS:
		world_state[key] = _copy(world.get(key))
	world_state["tiles"] = world.tiles.duplicate()
	world_state["rng_seed"] = world.rng.seed
	world_state["rng_state"] = world.rng.state

	var sim_state := {}
	for key in SIM_FIELDS:
		sim_state[key] = _copy(sim.get(key))
	sim_state["rng_seed"] = sim.rng.seed
	sim_state["rng_state"] = sim.rng.state
	sim_state["collector_index"] = -1

	var index := {}
	for i in sim.agents.size():
		index[sim.agents[i]] = i
	if sim.collector != null and index.has(sim.collector):
		sim_state["collector_index"] = int(index[sim.collector])

	var agents := []
	for a in sim.agents:
		var row := {}
		for key in AGENT_FIELDS:
			row[key] = _copy(a.get(key))
		var target_idx := -1
		if a.target_agent != null and index.has(a.target_agent):
			target_idx = int(index[a.target_agent])
		var attacker_idx := -1
		if a.last_attacker != null and index.has(a.last_attacker):
			attacker_idx = int(index[a.last_attacker])
		row["target_agent_index"] = target_idx
		row["last_attacker_index"] = attacker_idx
		agents.append(row)

	return {
		"version": SAVE_VERSION,
		"world": world_state,
		"sim": sim_state,
		"agents": agents,
	}


func restore(data: Dictionary, settings) -> Dictionary:
	if data.is_empty():
		return {}
	var version := int(data.get("version", 1))
	if version <= 0 or version > SAVE_VERSION:
		return {}
	var world_data = data.get("world", {})
	var sim_data = data.get("sim", {})
	if not (world_data is Dictionary) or not (sim_data is Dictionary):
		return {}

	var W = WorldC.new()
	if not world_data.has("tiles"):
		return {}
	W.configure(int(world_data.get("map_scale", W.map_scale)),
		int(world_data.get("base_size_x", W.base_size_x)),
		int(world_data.get("base_size_y", W.base_size_y)))
	for key in WORLD_FIELDS:
		if world_data.has(key):
			W.set(key, _copy(world_data[key]))
	var saved_tiles = world_data["tiles"]
	if not (saved_tiles is PackedByteArray) \
			or saved_tiles.size() != W.size_x * W.size_y:
		return {}
	W.tiles = saved_tiles.duplicate()
	W.rng.seed = int(world_data.get("rng_seed", 777))
	if world_data.has("rng_state"):
		W.rng.state = int(world_data["rng_state"])
	W.version = int(W.version) + 1
	W._astar = null
	W._astar_dirty = true
	W._blocked = {}

	var K = KingdomC.new()
	K.world = W
	# Load the run layer before applying tunables, then restore runtime state.
	K.challenge = _copy(sim_data.get("challenge", {}))
	if settings != null:
		settings.apply_to(K, W, true)
	K.world = W

	for key in SIM_FIELDS:
		if key != "challenge" and sim_data.has(key):
			K.set(key, _copy(sim_data[key]))

	if sim_data.has("rng_seed"):
		K.rng.seed = int(sim_data["rng_seed"])
	if sim_data.has("rng_state"):
		K.rng.state = int(sim_data["rng_state"])

	K._edge_cache = []
	K._edge_cache_version = -1
	K._building_tile_index = {}
	K._building_index_count = -1
	K._building_index_footprints = bool(K.building_footprints)
	K._removals = []

	_restore_world_caches(K, W, sim_data)
	K.map_area_scale = pow(float(W.map_scale), K.lair_density_exponent)
	K.den_seed_count = 3.0 * K.map_area_scale
	K.dens_max = 5.0 * K.map_area_scale
	K.wild_dens_max = 16.0 * K.map_area_scale
	K.fog_version = int(K.fog_version) + 1
	K._ensure_building_index()

	var agents := []
	var rows = data.get("agents", [])
	if rows is Array:
		for row in rows:
			if not (row is Dictionary):
				continue
			var a = AgentC.new()
			a.kingdom = K
			for key in AGENT_FIELDS:
				if row.has(key):
					a.set(key, _copy(row[key]))
			a.snap_visual = false
			a.updating = false
			agents.append(a)
	K.agents = agents
	for i in agents.size():
		var row: Dictionary = rows[i]
		var ti := int(row.get("target_agent_index", -1))
		if ti >= 0 and ti < agents.size():
			agents[i].target_agent = agents[ti]
		var ai := int(row.get("last_attacker_index", -1))
		if ai >= 0 and ai < agents.size():
			agents[i].last_attacker = agents[ai]
	var ci := int(sim_data.get("collector_index", -1))
	K.collector = agents[ci] if ci >= 0 and ci < agents.size() else null

	return {"sim": K, "world": W, "version": version}


func _restore_world_caches(K, W, sim_data: Dictionary) -> void:
	var count: int = W.size_x * W.size_y
	var has_fog: bool = sim_data.has("explored") \
		and sim_data["explored"] is PackedByteArray \
		and sim_data["explored"].size() == count
	if not has_fog:
		K.explored = PackedByteArray()
		K.explored.resize(count)
		K.explored.fill(0)
		if K.fog_enabled:
			K._stamp_explored(K.keep_pos, K.keep_reveal)
		else:
			K._reveal_everything()
	var has_open: bool = sim_data.has("open_tiles") \
		and sim_data["open_tiles"] is PackedByteArray \
		and sim_data["open_tiles"].size() == count
	if not has_open:
		K.open_tiles = PackedByteArray()
		K.open_tiles.resize(count)
		K.open_tile_total = 0
		K.open_tiles_explored = 0
		K.uncharted_open = {}
		for i in count:
			var t: int = W.tiles[i]
			if t == W.GRASS or t == W.FOREST:
				K.open_tiles[i] = 1
				K.open_tile_total += 1
				if K.explored[i] == 1:
					K.open_tiles_explored += 1
				else:
					K.uncharted_open[Vector2i(i % W.size_x, i / W.size_x)] = true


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


func save_game(sim, world) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("save", "version", SAVE_VERSION)
	cfg.set_value("save", "data", build_save_data(sim, world))
	var err := cfg.save(path)
	if use_local_storage and _ls_available():
		_ls_set(cfg.encode_to_text())
	return err


func load_game(settings) -> Dictionary:
	var data := {}
	if use_local_storage and _ls_available():
		var text := _ls_get()
		if text.strip_edges() != "":
			var cfg := ConfigFile.new()
			if cfg.parse(text) == OK:
				var d = cfg.get_value("save", "data", {})
				if d is Dictionary:
					data = d
	if data.is_empty() and FileAccess.file_exists(path):
		var cfg := ConfigFile.new()
		if cfg.load(path) == OK:
			var d = cfg.get_value("save", "data", {})
			if d is Dictionary:
				data = d
	if data.is_empty():
		return {}
	return restore(data, settings)


func has_save() -> bool:
	if use_local_storage and _ls_available():
		var text := _ls_get()
		if text.strip_edges() != "":
			return true
	return FileAccess.file_exists(path)
