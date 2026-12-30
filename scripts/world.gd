const GRASS := 0
const FOREST := 1
const WATER := 2
const MOUNTAIN := 3
const SWAMP := 4

# The map is a base 48x32 world scaled uniformly. MAP_SCALE 1 is the original
# realm; 3 gives a 144x96 wilderness (9x the ground). Blob counts scale with
# area so forest and marsh keep their shares instead of drowning in grass.
const BASE_SIZE_X := 48
const BASE_SIZE_Y := 32
const MAP_SCALE := 3
const SIZE_X := BASE_SIZE_X * MAP_SCALE
const SIZE_Y := BASE_SIZE_Y * MAP_SCALE

# Each type should end up near a third of the open land.
const FOREST_BLOBS := 9 * MAP_SCALE * MAP_SCALE
const FOREST_BLOB_SIZE := 48
const SWAMP_BLOBS := 9 * MAP_SCALE * MAP_SCALE
const SWAMP_BLOB_SIZE := 48
# Scattered stony outcrops break up the open land so mountain-edge lairs are
# not condemned to the map's outer ring. They stay small and low, unlike the
# forest and marsh regions.
const MOUNTAIN_BLOBS := 8 * MAP_SCALE
const MOUNTAIN_BLOB_SIZE := 16
const MOUNTAIN_BLOB_RADIUS := 4.5

# Live mirrors of the size/blob consts above (same pattern as kingdom.gd):
# the uppercase consts stay the code defaults, the lowercase vars are what
# generation reads, so pre-game settings can retune the wilderness before
# generate() runs. configure() derives the counts from the map scale;
# explicit blob settings applied afterwards win over the derived counts.
var map_scale: int = MAP_SCALE
var base_size_x: int = BASE_SIZE_X
var base_size_y: int = BASE_SIZE_Y
var size_x: int = SIZE_X
var size_y: int = SIZE_Y
var forest_blobs: int = FOREST_BLOBS
var forest_blob_size: int = FOREST_BLOB_SIZE
var swamp_blobs: int = SWAMP_BLOBS
var swamp_blob_size: int = SWAMP_BLOB_SIZE
var mountain_blobs: int = MOUNTAIN_BLOBS
var mountain_blob_size: int = MOUNTAIN_BLOB_SIZE
var mountain_blob_radius: float = MOUNTAIN_BLOB_RADIUS

func configure(p_map_scale: int, p_base_size_x: int, p_base_size_y: int) -> void:
	map_scale = maxi(1, p_map_scale)
	base_size_x = maxi(8, p_base_size_x)
	base_size_y = maxi(8, p_base_size_y)
	size_x = base_size_x * map_scale
	size_y = base_size_y * map_scale
	forest_blobs = 9 * map_scale * map_scale
	swamp_blobs = 9 * map_scale * map_scale
	mountain_blobs = 8 * map_scale

const DIRS_ALL := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var tiles := PackedByteArray()
var version := 0
var rng := RandomNumberGenerator.new()
# Godot's native A* handles real travel routes in C++; the scripted BFS is
# kept for depth-capped speculative searches (hero target probes).
var _astar: AStarGrid2D
var _astar_dirty := true

func generate(seed_value: int) -> void:
	rng.seed = seed_value
	tiles.resize(size_x * size_y)
	tiles.fill(GRASS)
	for x in size_x:
		for y in size_y:
			var border := x == 0 or y == 0 or x == size_x - 1 or y == size_y - 1
			var inner := x == 1 or y == 1 or x == size_x - 2 or y == size_y - 2
			if border or (inner and rng.randf() < 0.5):
				set_terrain(Vector2i(x, y), MOUNTAIN)
	var lake := Vector2i(rng.randi_range(4, size_x - 5), rng.randi_range(4, size_y - 5))
	for j in 8:
		var p := lake + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		if get_terrain(p) == GRASS:
			set_terrain(p, WATER)
	# Woods and marshes each claim roughly a third of the open land, so
	# clearing ground is a standing tradeoff rather than a rare luxury.
	# Seeds are chosen first, then the blobs grow together so neither type
	# can crowd the other out.
	var blobs: Array = []
	_seed_blobs(blobs, FOREST, forest_blobs, forest_blob_size)
	_seed_blobs(blobs, SWAMP, swamp_blobs, swamp_blob_size)
	_seed_blobs(blobs, MOUNTAIN, mountain_blobs, mountain_blob_size, mountain_blob_radius)
	_grow_blobs(blobs)
	for x in range(size_x / 2 - 6, size_x / 2 + 7):
		for y in range(size_y / 2 - 6, size_y / 2 + 7):
			set_terrain(Vector2i(x, y), GRASS)
	# Keep the capital's approaches open: an outcrop may not crowd the keep
	# or the ground its first fields and houses need.
	for x in range(size_x / 2 - 8, size_x / 2 + 9):
		for y in range(size_y / 2 - 8, size_y / 2 + 9):
			var p := Vector2i(x, y)
			if get_terrain(p) == MOUNTAIN:
				set_terrain(p, GRASS)
	version += 1

func _seed_blobs(blobs: Array, terrain: int, count: int, size: int,
		radius := 10.0) -> void:
	var centers: Array = []
	for i in count:
		var c := Vector2i(-1, -1)
		for attempt in 80:
			var p := Vector2i(rng.randi_range(3, size_x - 4), rng.randi_range(3, size_y - 4))
			if get_terrain(p) != GRASS:
				continue
			var clear := true
			for q in centers:
				if Vector2(p).distance_to(Vector2(q)) < 5.0:
					clear = false
					break
			if clear:
				c = p
				break
		if c.x < 0:
			continue
		centers.append(c)
		set_terrain(c, terrain)
		blobs.append({"terrain": terrain, "size": size, "center": c,
			"cells": [c], "radius": radius})

func _grow_blobs(blobs: Array) -> void:
	# Eden-style growth: expand each blob from its own frontier, one cell
	# per blob per round, so the three terrains end up in roughly equal
	# shares. Radius keeps each wood/marsh a region rather than a stain.
	var max_rounds := 0
	for b in blobs:
		max_rounds = maxi(max_rounds, int(b.size) * 8)
	for round in max_rounds:
		var progress := false
		for b in blobs:
			if b.cells.size() >= int(b.size):
				continue
			for attempt in 16:
				var base: Vector2i = b.cells[rng.randi_range(0, b.cells.size() - 1)]
				var d: Vector2i = DIRS_ALL[rng.randi_range(0, DIRS_ALL.size() - 1)]
				var p := base + d
				if not in_bounds(p) or get_terrain(p) != GRASS:
					continue
				if Vector2(p).distance_to(Vector2(b.center)) > float(b.get("radius", 10.0)):
					continue
				set_terrain(p, int(b.terrain))
				b.cells.append(p)
				progress = true
				break
		if not progress:
			break

func get_terrain(p: Vector2i) -> int:
	if not in_bounds(p):
		return MOUNTAIN
	return tiles[p.y * size_x + p.x]

func set_terrain(p: Vector2i, t: int) -> void:
	if in_bounds(p):
		var i: int = p.y * size_x + p.x
		if tiles[i] == t:
			return
		tiles[i] = t
		_astar_dirty = true
		version += 1

func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < size_x and p.y < size_y

func is_buildable(p: Vector2i) -> bool:
	return in_bounds(p) and get_terrain(p) == GRASS

func _walkable(p: Vector2i) -> bool:
	var t := get_terrain(p)
	return t == GRASS or t == FOREST or t == SWAMP

func is_walkable(p: Vector2i) -> bool:
	return in_bounds(p) and _walkable(p)

var _blocked := {}

func _passable(p: Vector2i) -> bool:
	return in_bounds(p) and _walkable(p) and not _blocked.has(p)

func set_blocked_tiles(blocked: Dictionary) -> void:
	# Dynamic obstacles (buildings, outside units) ride the same A* grid as
	# terrain. Only the diff is applied so repeated queries stay cheap.
	if _astar == null or _astar_dirty:
		_blocked = blocked.duplicate()
		return
	for p in _blocked:
		if not blocked.has(p):
			_astar.set_point_solid(p, not _walkable(p))
	for p in blocked:
		if not _blocked.has(p):
			_astar.set_point_solid(p, true)
	_blocked = blocked.duplicate()

func _ensure_astar() -> void:
	if _astar != null and not _astar_dirty:
		return
	if _astar == null:
		_astar = AStarGrid2D.new()
		_astar.region = Rect2i(0, 0, size_x, size_y)
		_astar.cell_size = Vector2.ONE
		_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_astar.update()
	for y in size_y:
		for x in size_x:
			var p := Vector2i(x, y)
			_astar.set_point_solid(p, not _walkable(p))
	for p in _blocked:
		if in_bounds(p):
			_astar.set_point_solid(p, true)
	_astar_dirty = false

func find_path(from: Vector2i, to: Vector2i, max_depth := -1,
		blocked := {}) -> Array:
	# Real travel uses Godot's native A*; a non-negative `max_depth` asks for
	# a small speculative BFS instead (hero target probes) so those never
	# flood the map. Both return the tile list after `from` through `to`.
	var result: Array = []
	set_blocked_tiles(blocked)
	if from == to or not _passable(to) or not _passable(from):
		return result
	if max_depth == 0:
		return result
	if _adjacent_walk(from, to):
		return [to]
	if max_depth < 0:
		_ensure_astar()
		var routed: Array = _astar.get_id_path(from, to)
		if not routed.is_empty():
			routed.pop_front()
		return routed
	var prev := {}
	var depth := {from: 0}
	prev[from] = from
	var queue: Array = [from]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var next_depth: int = int(depth[cur]) + 1
		if max_depth >= 0 and next_depth > max_depth:
			continue
		for d in DIRS_ALL:
			var n: Vector2i = cur + d
			if not in_bounds(n) or prev.has(n) or not _passable(n):
				continue
			# Diagonal moves must not squeeze between two blocked tiles.
			if d.x != 0 and d.y != 0:
				if not _passable(cur + Vector2i(d.x, 0)) \
						or not _passable(cur + Vector2i(0, d.y)):
					continue
			prev[n] = cur
			depth[n] = next_depth
			if n == to:
				cur = n
				while cur != from:
					result.push_front(cur)
					cur = prev[cur]
				return result
			queue.append(n)
	if not prev.has(to):
		return result
	var cur := to
	while cur != from:
		result.push_front(cur)
		cur = prev[cur]
	return result

func _adjacent_walk(from: Vector2i, to: Vector2i) -> bool:
	# One-step shortcut: a hop to a neighbouring walkable tile needs no
	# search at all.
	for d in DIRS_ALL:
		if from + d == to and _passable(from + d):
			return true
	return false

func mountain_edge_sites() -> Array:
	# Mountain tiles with at least one walkable neighbour — where dens can
	# squat and send warbands down into the realm.
	var sites: Array = []
	for y in size_y:
		for x in size_x:
			var p := Vector2i(x, y)
			if get_terrain(p) != MOUNTAIN:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _walkable(p + d):
					sites.append(p)
					break
	return sites

func find_terrain(t: int) -> Vector2i:
	for y in size_y:
		for x in size_x:
			if tiles[y * size_x + x] == t:
				return Vector2i(x, y)
	return Vector2i(-1, -1)
