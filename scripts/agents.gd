extends RefCounted

# Pure sim agent (peasant / tax collector / goblin raider / guard). Runs
# headless; the view only reads pos/state/carrying/hp for drawing.

const SPEED := 3.0 # tiles per tick
const FLEE_AT := 1 # lowest hp at which a fighter breaks and runs home
# Fighters do not all lose their nerve at the same point. Each one carries
# a rolled nerve value that nudges its breaking threshold around the base
# share of its health, so some run early and some fight to the last breath.
const HERO_FLEE_BASE := 1.0 / 3.0
const HERO_FLEE_JITTER := 0.10
const MONSTER_FLEE_BASE := 0.25
const MONSTER_FLEE_JITTER := 0.15

const IDLE := "idle"
const TO_TARGET := "to_target"
const ACTING := "acting"
const RETURNING := "returning"
const FLEEING := "fleeing"

const FARM := "farm"
const BUILD := "build"
const REPAIR := "repair"
const COLLECT := "collect"
const RAID := "raid"
const INTERCEPT := "intercept"
const PATROL := "patrol"
const ASSAULT := "assault"

# Hero quest purposes (M4). ASSAULT is shared with the guard stub; the rest
# are hero-only legs of the fight/rest/shop loop.
const RECRUIT := "recruit"
const SHOP := "shop"
const REST := "rest"
const TREASURE := "treasure"
const ASSIST := "assist"

# M6.1 leisure legs: hunting game at a warren, prayer at a shrine, an
# evening at the tavern.
const PRAY := "pray"
const CAROUSE := "carouse"

# M7.2: buy forged gear from the blacksmith's stock.
const GEAR := "gear"

# Over the realm's hero cap, a restless hero may simply walk out.
const LEAVE := "leave"

# Goblin behavior states (personal, weighted-random; the den overlays its
# own mood on the idle warband). LURK is never a movement purpose.
const LURK := "lurk"
const WANDER := "wander"
const PROWL := "prowl"
const FORAGE := "forage"

# M6.1 wild creatures: a predator's leg to a prey den (or a farm, when the
# wild prey is gone). FORAGE doubles as the rabbit's graze leg.
const HUNT := "hunt"

# M6.2 bandits: shadow a laden purse and lift it on the road.
const MUG := "mug"

# M5: hero exploration leg — chart the unknown when nothing is known.
const EXPLORE := "explore"

# M6.3: the druid's leg — tend a wild lair and its larder.
const PROTECT := "protect"
# M6.3: labour on a terrain worksite (drain marsh / clear woods).
const TERRAIN := "terrain"

var kind := "peasant"
# A hero dismissed by the crown stops being the realm's agent immediately,
# even while still walking off the map: no vision, no duties, no allegiance.
var kingdom_owned := true
var pos := Vector2.ZERO
var state := IDLE
var purpose := ""
var target := Vector2i.ZERO
# Where the current movement is headed. Building targets route to a doorstep
# while this keeps the building origin so arrival can step inside.
var move_dest := Vector2i(-1, -1)
# Building origin while sheltered indoors, or (-1, -1) when on the map.
var inside := Vector2i(-1, -1)
# Set when a simulation step placed the unit directly (entering or leaving
# a building), so the view snaps instead of interpolating across the jump.
var snap_visual := false
# First outside position after spawn, so a unit that enters a building in its
# birth tick still visibly walks in from the doorstep.
var initial_pos := Vector2.ZERO
# Doorstep reached on the previous tick; the next tick is spent going inside.
var enter_pending := Vector2i(-1, -1)
# Exit request made from indoors; the unit leaves on a later tick.
var exit_pending := Vector2i(-1, -1)
var exit_wait := false
var inside_acted := false
var updating := false
var work_left := 0
var carrying := 0
var pouch := 0
var round_list := []
var path := []
var kingdom: Object
var hp := 0
var max_hp := 0
var home := Vector2i.ZERO
var target_agent = null
var speed := SPEED
# Behavior layer (goblins): current personal state and how long it persists.
var behavior := LURK
var behavior_left := 0
var fighting := false
# Presentation only: the aim of this tick's swing at a unit or structure.
var swing_target := Vector2.INF
var heal_cd := 0
var loot_kind := ""
# Hero layer (M4): class row id, scored goal, and the usual leveling kit.
var hero_class := ""
var goal := ""
# The place the current goal is pinned to, so a hero can pick the same
# venture back up after a fight instead of re-rolling a new one.
var goal_target := Vector2i(-1, -1)
# Set when the current goal's work at its target is finished, so the next
# idle moment draws a new goal instead of resuming the completed one.
var goal_done := false
# Why a hero is walking out, for the roster's recent-history record.
var leave_reason := ""
var history_recorded := false
var quest_den := Vector2i.ZERO
var level := 1
var xp := 0
var fatigue := 0
var decision_left := 0
# M7.2: forged gear points bought at the blacksmith; each adds to melee.
var gear := 0
# M5 fog bookkeeping: last tile this agent already revealed from.
var fog_tile := Vector2i(-1, -1)
# M6.1 wild ecology: species row id for creature agents.
var species := ""
# Leisure cooldown (M6.1): ticks during which hunt/carouse are off the
# books after a round of them, so idle hours rotate instead of repeating.
var leisure_left := 0
# M7.3: undead allegiance and the loyalty clock of a raised servant.
var undead_side := "" # "ally" or "hostile"
var decay_left := 0
# The last agent that struck this one this step, so a creature only fights
# back when attacked rather than lashing out at anything nearby.
var last_attacker = null
# A stable per-fighter nerve roll in [-1, 1] used to vary the flee point.
var flee_nerve := 0.0

func setup(k, kind_value: String, spawn: Vector2i) -> void:
	kingdom = k
	kind = kind_value
	pos = Vector2(spawn) + Vector2(0.5, 0.5)
	flee_nerve = kingdom.rng.randf_range(-1.0, 1.0)
	# Pace comes from the kingdom's live override (settings screen); the
	# SPEED const above remains the code default it was seeded from.
	speed = float(kingdom.agent_speed)
	match kind:
		"goblin":
			hp = kingdom.goblin_hp
			max_hp = hp
			# Warbands march with a stagger so they don't arrive as one blob,
			# but never faster than a guard.
			speed = float(kingdom.agent_speed) * (0.55 + 0.2 * kingdom.rng.randf())
		"guard":
			hp = kingdom.guard_hp
			max_hp = hp
		"peasant":
			hp = kingdom.peasant_hp
			max_hp = hp
		"bandit":
			hp = kingdom.bandit_hp
			max_hp = hp
		"creature":
			# Species must be set before setup(); stats come from the row.
			var stats: Dictionary = kingdom.creature_stats[species]
			speed = stats.speed
			hp = stats.hp
			max_hp = hp
	if kingdom.unit_collision:
		var t: Vector2i = kingdom.free_spawn_tile(spawn)
		pos = Vector2(t) + Vector2(0.5, 0.5)
	initial_pos = pos

func tile() -> Vector2i:
	if inside.x >= 0:
		return inside
	return Vector2i(floori(pos.x), floori(pos.y))

func adjacent_to(t: Vector2i) -> bool:
	return Vector2(tile()).distance_to(Vector2(t)) <= 1.5

func assign(dest: Vector2i, new_purpose: String) -> bool:
	enter_pending = Vector2i(-1, -1)
	exit_pending = Vector2i(-1, -1)
	exit_wait = false
	purpose = new_purpose
	target = dest
	state = TO_TARGET
	path = kingdom.path_for(self, dest)
	# A unit inside a building builds its path after it exits.
	if path.is_empty() and exit_pending.x < 0 and not kingdom.at_assigned_target(self, dest, new_purpose):
		state = IDLE
		purpose = ""
		target = Vector2i(-1, -1)
		move_dest = Vector2i(-1, -1)
		return false
	return true

func chase(other) -> void:
	enter_pending = Vector2i(-1, -1)
	exit_pending = Vector2i(-1, -1)
	exit_wait = false
	purpose = INTERCEPT
	target_agent = other
	target = other.tile()
	state = TO_TARGET
	path = kingdom.path_for(self, target)

func start_round(stops: Array) -> void:
	enter_pending = Vector2i(-1, -1)
	exit_pending = Vector2i(-1, -1)
	exit_wait = false
	round_list = stops.duplicate()
	purpose = COLLECT
	target = round_list.pop_front()
	state = TO_TARGET
	path = kingdom.path_for(self, target)

func flee_to(dest: Vector2i) -> void:
	enter_pending = Vector2i(-1, -1)
	exit_pending = Vector2i(-1, -1)
	exit_wait = false
	# Fighters break for home; mountain dens are reached via their doorstep.
	if kind == "goblin":
		dest = kingdom.den_doorstep(home, tile())
	state = FLEEING
	path = kingdom.path_for(self, dest)

func flee_threshold() -> int:
	# Nerve shifts the breaking point around a base share of the fighter's
	# health: heroes generally fall back when clearly losing, while most
	# rank-and-file monsters hold out until their last scraps of health.
	var base := float(kingdom.monster_flee_base) if kingdom != null else MONSTER_FLEE_BASE
	var jitter := float(kingdom.monster_flee_jitter) if kingdom != null else MONSTER_FLEE_JITTER
	if kind == "hero" and kingdom != null:
		base = float(kingdom.hero_flee_base)
		jitter = float(kingdom.hero_flee_jitter)
	var fraction: float = maxf(0.0, base + jitter * flee_nerve)
	var threshold := int(ceil(max_hp * fraction))
	var flee_at: int = int(kingdom.flee_at) if kingdom != null else FLEE_AT
	return clampi(threshold, flee_at, maxi(flee_at, max_hp - 1))

func hurt(n: int) -> void:
	hp -= n
	# Fighters break for home before dying: the exact point varies with each
	# fighter's nerve, so a wounded hero limps to the tavern while raiders
	# and beasts often run only at the last moment.
	var break_at := flee_threshold()
	if hp > 0 and hp <= break_at and state != FLEEING:
		# Fighters break for home. Heroes fall back to the tavern (or the
		# keep when there is none) and come back once rested and healed.
		if kind == "hero":
			fatigue = maxi(fatigue, kingdom.hero_fatigue_max)
			flee_to(kingdom.hero_rest_spot(self))
		else:
			flee_to(home)

func update() -> void:
	var was_inside: bool = inside.x >= 0
	updating = true
	if exit_pending.x >= 0:
		if exit_wait:
			exit_wait = false
		else:
			_begin_exit()
	else:
		# Combat interrupts behavior: while engaged, hold ground and defend; once
		# the threat passes, resume whatever was underway. A fighter already
		# breaking for home (FLEEING) keeps running — breaking off is the point.
		if state != FLEEING and fighting:
			if kingdom.adjacent_foes(self) == 0:
				fighting = false
			else:
				_finish_update(was_inside)
				return
		match state:
			TO_TARGET, RETURNING, FLEEING:
				_walk()
			ACTING:
				work_left -= 1
				if work_left <= 0:
					_finish_work()
	_finish_update(was_inside)

func _finish_update(was_inside: bool) -> void:
	if was_inside and inside.x >= 0:
		inside_acted = true
	updating = false

func _begin_exit() -> void:
	var dest: Vector2i = exit_pending
	exit_pending = Vector2i(-1, -1)
	exit_wait = false
	if not kingdom.leave_building(self, dest):
		return
	path = kingdom.path_for(self, dest)
	move_dest = dest

func _walk() -> void:
	var budget: float = speed
	var stalled := false
	while budget > 0.0 and not path.is_empty():
		var next_tile: Vector2i = path[0]
		if kingdom.unit_collision \
				and (kingdom.tile_occupied(next_tile, self) \
					or kingdom.building_origin_at(next_tile).x >= 0):
			if not kingdom.repath_agent(self):
				stalled = true
				break
			continue
		var next: Vector2 = Vector2(next_tile) + Vector2(0.5, 0.5)
		var step := next - pos
		var d := step.length()
		if d <= budget:
			pos = next
			path.remove_at(0)
			budget -= d
		else:
			pos += step * (budget / d)
			budget = 0.0
	if path.is_empty() and not stalled:
		_arrived()

func _arrived() -> void:
	var dest: Vector2i = move_dest if move_dest.x >= 0 else target
	if state == TO_TARGET \
			and not kingdom.at_assigned_target(self, dest, purpose):
		enter_pending = Vector2i(-1, -1)
		exit_pending = Vector2i(-1, -1)
		exit_wait = false
		path = []
		state = IDLE
		purpose = ""
		target = Vector2i(-1, -1)
		move_dest = Vector2i(-1, -1)
		return
	var entered := false
	if kingdom.unit_collision and kingdom.can_enter_on_arrival(self, state, purpose):
		var origin: Vector2i = kingdom.building_origin_at(dest)
		if origin.x >= 0 and kingdom.near_building(self, origin, 1):
			if inside != origin:
				if enter_pending != origin:
					enter_pending = origin
					return
				enter_pending = Vector2i(-1, -1)
				kingdom.enter_building(self, origin)
				entered = true
		else:
			enter_pending = Vector2i(-1, -1)
	else:
		enter_pending = Vector2i(-1, -1)
	if entered and (state == RETURNING or state == FLEEING):
		return
	match state:
		TO_TARGET:
			match purpose:
				FARM:
					state = ACTING
					work_left = kingdom.farm_work_ticks
				BUILD, COLLECT, TERRAIN, REPAIR:
					state = ACTING
					work_left = 1
				RAID:
					state = ACTING
					work_left = 1
				INTERCEPT, ASSAULT:
					state = ACTING
					work_left = 1
				MUG:
					# The lift itself is quick; the shadowing is the work.
					state = ACTING
					work_left = 1
				HUNT:
					# A hero's spot of hunting takes a little while; a
					# predator's pounce is over in one bound.
					state = ACTING
					work_left = kingdom.hero_hunt_ticks if kind == "hero" else 1
				PROTECT:
					# A druid settles in to tend the wilds.
					state = ACTING
					work_left = kingdom.hero_protect_ticks
				PATROL:
					state = ACTING
					work_left = kingdom.guard_patrol_wait
				FORAGE:
					state = ACTING
					work_left = kingdom.gather_ticks
				RECRUIT, WANDER, PROWL:
					# Settle in / loiter where the behavior put us until it
					# expires.
					state = IDLE
					purpose = ""
				EXPLORE:
					# A new horizon is a lesson in itself.
					kingdom.hero_explore(self)
					state = IDLE
					purpose = ""
				LEAVE:
					kingdom.hero_leave(self)
					state = IDLE
					purpose = ""
				SHOP, GEAR, TREASURE, ASSIST:
					state = ACTING
					work_left = 1
				PRAY:
					state = ACTING
					work_left = kingdom.hero_pray_ticks
				CAROUSE:
					state = ACTING
					work_left = kingdom.hero_carouse_ticks
				REST:
					state = ACTING
					work_left = kingdom.hero_rest_ticks
		RETURNING:
			if purpose == RAID:
				kingdom.raid_returned(self)
			else:
				kingdom.deliver(self)
				state = IDLE
				purpose = ""
		FLEEING:
			match kind:
				"goblin":
					# Regroup at the den; wounds heal slowly there.
					state = IDLE
					purpose = ""
				"bandit":
					# Lie low at camp until the watch loses interest.
					target_agent = null
					fighting = false
					state = IDLE
					purpose = ""
				"guard":
					hp = max_hp
					state = IDLE
					purpose = ""
				"hero":
					# Lick wounds at the tavern; the next decision will be
					# rest, which heals.
					fighting = false
					state = IDLE
					purpose = ""
				_:
					kingdom.deliver(self)
					state = IDLE
					purpose = ""

func _finish_work() -> void:
	match purpose:
		FARM:
			# A cursed field yields nothing: the harvest withers in the rows.
			carrying = 0 if kingdom.is_cursed(target) else kingdom.farm_carry
			state = RETURNING
			path = kingdom.path_for(self, kingdom.keep_pos)
		BUILD:
			# Site progress persists across builders; the site may also have
			# been razed mid-walk, in which case the builder simply gives up.
			if not kingdom.buildings.has(target):
				state = IDLE
				purpose = ""
			elif kingdom.tick_build(target):
				state = IDLE
				purpose = ""
			else:
				work_left = 1
		TERRAIN:
			# Land work persists at the tile until the last labour tick.
			if not kingdom.terrain_works.has(target):
				state = IDLE
				purpose = ""
			elif kingdom.tick_terrain(target):
				state = IDLE
				purpose = ""
			else:
				work_left = 1
		REPAIR:
			# Peasants patch a damaged structure a little at a time until it
			# stands whole again (or the site is gone).
			if kingdom.tick_repair(target):
				state = IDLE
				purpose = ""
			else:
				work_left = 1
		COLLECT:
			if kingdom.buildings.has(target):
				pouch += kingdom.take_tax(target)
			_advance_round()
		RAID:
			if kind == "undead" or kind == "rat":
				if kind == "undead":
					kingdom.undead_raid(self)
				else:
					kingdom.rat_raid(self)
				state = RETURNING
				purpose = ""
				path = kingdom.path_for(self, home)
			elif not kingdom.buildings.has(target) \
					or not kingdom.buildings[target].complete:
				# The work is done (or the site was abandoned); head home.
				state = RETURNING
				path = kingdom.path_for(self, kingdom.den_doorstep(home, tile()))
			else:
				# Damage lands in the combat step, where hit feedback rides
				# the same frame. Keep hammering until the structure falls.
				work_left = 1
		FORAGE:
			# Goblins haul grubs by the armful; wild creatures graze light.
			carrying = kingdom.forage_carry if kind != "creature" \
				else kingdom.creature_stats[species].carry
			loot_kind = "food"
			state = RETURNING
			var dest: Vector2i = kingdom.den_doorstep(home, tile()) \
				if kind == "goblin" else home
			path = kingdom.path_for(self, dest)
		PROTECT:
			kingdom.hero_protect(self)
			state = IDLE
			purpose = ""
		HUNT:
			if kind == "hero":
				# The hero's spot of hunting: thin the warren's game.
				kingdom.hero_hunt(self)
				state = IDLE
				purpose = ""
			else:
				# Live prey: close in and let combat resolve the kill. Keep the
				# quarry and HUNT purpose so the predator only strikes what it
				# is actually chasing (combat handles the blow).
				if target_agent != null:
					state = IDLE
				else:
					# The predator's kill lands in the home den's larder.
					kingdom.hunt_strike(target, self)
					state = RETURNING
					path = kingdom.path_for(self, home)
		MUG:
			# The purse is lifted; the bandit slips back to camp with it.
			kingdom.bandit_mug(self)
		SHOP:
			kingdom.hero_shop(self)
			state = IDLE
			purpose = ""
		GEAR:
			kingdom.hero_buy_gear(self)
			state = IDLE
			purpose = ""
		REST:
			kingdom.hero_rest(self)
			state = IDLE
			purpose = ""
		PRAY:
			kingdom.hero_pray(self)
			state = IDLE
			purpose = ""
		CAROUSE:
			kingdom.hero_carouse(self)
			state = IDLE
			purpose = ""
		TREASURE:
			kingdom.hero_take_loot(self)
			state = IDLE
			purpose = ""
		ASSIST:
			kingdom.hero_assist(self)
			state = IDLE
			purpose = ""
		ASSAULT:
			# Hero work: the kingdom decides whether the quest continues
			# (keeps ACTING) or the den fell (sets IDLE).
			if kind == "undead":
				kingdom.undead_assault_tick(self)
			else:
				kingdom.hero_assault_tick(self)
		INTERCEPT, PATROL:
			state = IDLE
			purpose = ""

func _advance_round() -> void:
	if round_list.is_empty():
		state = RETURNING
		path = kingdom.path_for(self, kingdom.keep_pos)
	else:
		target = round_list.pop_front()
		state = TO_TARGET
		path = kingdom.path_for(self, target)
