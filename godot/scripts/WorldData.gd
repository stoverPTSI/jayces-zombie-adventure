class_name WorldData
extends RefCounted

const TileType = GameConfig.TileType

var width := GameConfig.WORLD_W
var height := GameConfig.WORLD_H
var surface_y := GameConfig.SURFACE_Y

var tiles: Array = []
var tile_hp: Array = []
var max_hp: Array = []
var light: Array = [] # 0 = hidden, 1 = explored, 2 = lit

var loot_spots: Array[Dictionary] = []
var chambers: Array[Dictionary] = []
var landmarks: Array[Dictionary] = []

var start_tx := 60
var start_floor_ty := 15
var helipad_tx := 86

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	for y in range(height):
		var row_t := []
		var row_hp := []
		var row_m := []
		var row_l := []
		row_t.resize(width)
		row_hp.resize(width)
		row_m.resize(width)
		row_l.resize(width)
		row_t.fill(TileType.SKY)
		row_hp.fill(0.0)
		row_m.fill(0.0)
		row_l.fill(0)
		tiles.append(row_t)
		tile_hp.append(row_hp)
		max_hp.append(row_m)
		light.append(row_l)
	generate()


func hardness_for(type: int) -> float:
	match type:
		TileType.GRASS:
			return 1.6
		TileType.DIRT:
			return 2.0
		TileType.CLAY:
			return 4.0
		TileType.ROCK:
			return 7.0
		TileType.BUNKER_WALL:
			return 9.0
		TileType.HATCH_CLOSED, TileType.HATCH_OPEN:
			return 120.0
		_:
			return 0.0


func in_bounds(tx: int, ty: int) -> bool:
	return tx >= 0 and ty >= 0 and tx < width and ty < height


func set_tile(tx: int, ty: int, type: int) -> void:
	if not in_bounds(tx, ty):
		return
	tiles[ty][tx] = type
	var hp := hardness_for(type)
	tile_hp[ty][tx] = hp
	max_hp[ty][tx] = hp


func get_tile(tx: int, ty: int) -> int:
	if not in_bounds(tx, ty):
		return TileType.BEDROCK
	return tiles[ty][tx]


func is_solid_for_zombie(tx: int, ty: int) -> bool:
	var t := get_tile(tx, ty)
	return (
		t == TileType.GRASS
		or t == TileType.DIRT
		or t == TileType.CLAY
		or t == TileType.ROCK
		or t == TileType.BEDROCK
		or t == TileType.BUNKER_WALL
		or t == TileType.HATCH_CLOSED
	)


func is_passable_for_friendly(tx: int, ty: int) -> bool:
	var t := get_tile(tx, ty)
	return (
		t == TileType.SKY
		or t == TileType.TUNNEL
		or t == TileType.HATCH_OPEN
		or t == TileType.HATCH_CLOSED
	)


func is_diggable(tx: int, ty: int) -> bool:
	if tx <= 0 or tx >= width - 1 or ty < surface_y or ty >= height - 1:
		return false
	var t := get_tile(tx, ty)
	return (
		t == TileType.GRASS
		or t == TileType.DIRT
		or t == TileType.CLAY
		or t == TileType.ROCK
		or t == TileType.BUNKER_WALL
	)


func is_climbable(tx: int, ty: int) -> bool:
	var t := get_tile(tx, ty)
	return t == TileType.TUNNEL or t == TileType.HATCH_OPEN or t == TileType.HATCH_CLOSED


func generate() -> void:
	# 1. Randomized geological strata
	var phase1 := _rng.randf_range(0.0, TAU)
	var phase2 := _rng.randf_range(0.0, TAU)
	var dirt_base := _rng.randi_range(7, 9)
	var clay_base := _rng.randi_range(18, 21)

	for y in range(height):
		for x in range(width):
			if y < surface_y:
				set_tile(x, y, TileType.SKY)
				light[y][x] = 2
			elif y == surface_y:
				set_tile(x, y, TileType.GRASS)
				light[y][x] = 2
			elif y == height - 1 or x == 0 or x == width - 1:
				set_tile(x, y, TileType.BEDROCK)
			elif y <= surface_y + dirt_base - 2:
				set_tile(x, y, TileType.DIRT)
			elif y <= surface_y + clay_base - 1:
				var noise := sin(float(x) * 0.35 + phase1) * 1.6
				set_tile(x, y, TileType.DIRT if float(y) + noise <= float(surface_y + dirt_base) else TileType.CLAY)
			else:
				var noise2 := cos(float(x) * 0.25 + phase2) * 1.7
				set_tile(x, y, TileType.CLAY if float(y) + noise2 <= float(surface_y + clay_base) else TileType.ROCK)

	# 2. Randomized starter surface hatch & dugout
	start_tx = _rng.randi_range(16, width - 17)
	var shaft_depth := _rng.randi_range(1, 2)
	var left_span := _rng.randi_range(1, 3)
	var right_span := _rng.randi_range(1, 3)

	set_tile(start_tx, surface_y, TileType.HATCH_CLOSED)
	for dy in range(1, shaft_depth + 1):
		set_tile(start_tx, surface_y + dy, TileType.TUNNEL)
	for dx in range(-left_span, right_span + 1):
		var tx := clampi(start_tx + dx, 2, width - 3)
		set_tile(tx, surface_y + shaft_depth + 1, TileType.TUNNEL)
		set_tile(tx, surface_y + shaft_depth + 2, TileType.TUNNEL)
	start_floor_ty = surface_y + shaft_depth + 3

	# 3. Randomized Extraction Helipad (>= 26 tiles from start)
	var helipad_candidates: Array[int] = []
	for tx in range(10, width - 10):
		if abs(tx - start_tx) >= 26:
			helipad_candidates.append(tx)
	helipad_tx = helipad_candidates[_rng.randi_range(0, helipad_candidates.size() - 1)]
	landmarks.append({"tx": helipad_tx, "kind": "helipad", "width": 5})

	# Randomized surface landmarks
	var landmark_pool := [
		{"kind": "house", "width": 5},
		{"kind": "house", "width": 5},
		{"kind": "car", "width": 3},
		{"kind": "car", "width": 3},
		{"kind": "tree", "width": 2},
		{"kind": "tree", "width": 2},
		{"kind": "tree", "width": 2},
		{"kind": "lamp", "width": 1},
		{"kind": "lamp", "width": 1},
	]
	for spec in landmark_pool:
		for _attempt in range(40):
			var ltx := _rng.randi_range(5, width - 8)
			var half_w := float(spec["width"]) * 0.5
			if abs(ltx - start_tx) < half_w + 3.5:
				continue
			if abs(ltx - helipad_tx) < half_w + 4.5:
				continue
			var overlaps := false
			for lm in landmarks:
				var min_gap := (float(lm["width"]) + float(spec["width"])) * 0.5 + 1.5
				if abs(float(ltx) - float(lm["tx"])) < min_gap:
					overlaps = true
					break
			if not overlaps:
				landmarks.append({"tx": ltx, "kind": spec["kind"], "width": spec["width"]})
				break

	# 4. Randomized surface supply crates
	var crate_count := _rng.randi_range(9, 11)
	var crate_xs: Array[int] = []
	for i in range(crate_count):
		for _attempt in range(50):
			var ctx := _rng.randi_range(6, width - 7)
			if abs(ctx - start_tx) < 6:
				continue
			var too_close := false
			for existing in crate_xs:
				if abs(existing - ctx) < 7:
					too_close = true
					break
			if not too_close:
				crate_xs.append(ctx)
				loot_spots.append({
					"id": "surface_%d" % i,
					"wx": float(ctx) + 0.5,
					"wy": 0.0,
					"kind": "surface_crate",
					"opened": false,
					"parachute_wy": -999.0,
				})
				break

	# 5. Shuffled Family Chambers (Shane, Dad, Jim)
	var comp_ids := ["shane", "dad", "jim"]
	_shuffle_array(comp_ids)
	var depth_bands := [
		[surface_y + 5, surface_y + 10],
		[surface_y + 12, surface_y + 19],
		[surface_y + 21, surface_y + 29],
	]
	for idx in range(comp_ids.size()):
		var cid: String = comp_ids[idx]
		var min_ty: int = depth_bands[idx][0]
		var max_ty: int = depth_bands[idx][1]
		var chosen := Vector2i(-1, -1)
		for attempt in range(100):
			var cx := _rng.randi_range(6, width - 7)
			var cy := _rng.randi_range(min_ty, max_ty)
			if Vector2(cx - start_tx, cy - (start_floor_ty - 1)).length() < 12.0:
				continue
			var min_sp := 18.0 if attempt < 70 else 10.0
			var bad := false
			for ch in chambers:
				if Vector2(ch["tx"] - cx, ch["ty"] - cy).length() < min_sp:
					bad = true
					break
			if not bad:
				chosen = Vector2i(cx, cy)
				break
		if chosen.x < 0:
			chosen = Vector2i(_rng.randi_range(6, width - 7), _rng.randi_range(min_ty, max_ty))
		_carve_chamber(cid, chosen.x, chosen.y)

	# 6. Fully randomized buried weapon caches
	var first_early := "axe" if _rng.randf() < 0.5 else "pistol"
	var second_early := "pistol" if first_early == "axe" else "axe"
	var bonus_shallow := "axe" if _rng.randf() < 0.5 else "sword"
	var bonus_mid := "sword" if _rng.randf() < 0.5 else "shotgun"

	var left_ok := start_tx - 22 >= 6
	var right_ok := start_tx + 22 <= width - 8
	var go_left := (_rng.randf() < 0.5) if (left_ok and right_ok) else left_ok
	var early_min_x := maxi(6, start_tx - 22) if go_left else mini(width - 8, start_tx + 10)
	var early_max_x := maxi(6, start_tx - 10) if go_left else mini(width - 8, start_tx + 22)

	var cache_specs := [
		{"tx": [early_min_x, early_max_x], "ty": [surface_y + 4, surface_y + 8], "wep": first_early},
		{"tx": [6, width - 8], "ty": [surface_y + 4, surface_y + 9], "wep": second_early},
		{"tx": [6, width - 8], "ty": [surface_y + 4, surface_y + 9], "wep": bonus_shallow},
		{"tx": [6, width - 8], "ty": [surface_y + 10, surface_y + 19], "wep": "sword"},
		{"tx": [6, width - 8], "ty": [surface_y + 10, surface_y + 19], "wep": "shotgun"},
		{"tx": [6, width - 8], "ty": [surface_y + 10, surface_y + 19], "wep": "pistol"},
		{"tx": [6, width - 8], "ty": [surface_y + 10, surface_y + 19], "wep": bonus_mid},
		{"tx": [6, width - 8], "ty": [surface_y + 20, surface_y + 31], "wep": "rifle"},
		{"tx": [6, width - 8], "ty": [surface_y + 20, surface_y + 31], "wep": "shotgun"},
		{"tx": [6, width - 8], "ty": [surface_y + 20, surface_y + 31], "wep": "rifle"},
		{"tx": [6, width - 8], "ty": [surface_y + 20, surface_y + 31], "wep": "rifle"},
	]

	for i in range(cache_specs.size()):
		var spec: Dictionary = cache_specs[i]
		var pos := _pick_free_cache_tile(spec["tx"][0], spec["tx"][1], spec["ty"][0], spec["ty"][1])
		set_tile(pos.x, pos.y, TileType.TUNNEL)
		if pos.x + 1 < width - 2:
			set_tile(pos.x + 1, pos.y, TileType.TUNNEL)
		var world_center := GameConfig.tile_to_world_center(pos.x, pos.y)
		loot_spots.append({
			"id": "cache_%d" % i,
			"wx": world_center.x,
			"wy": float(surface_y - pos.y) - 1.0,
			"kind": "buried_cache",
			"opened": false,
			"weapon": spec["wep"],
			"parachute_wy": -999.0,
		})


func _pick_free_cache_tile(min_tx: int, max_tx: int, min_ty: int, max_ty: int) -> Vector2i:
	for attempt in range(120):
		var tx := _rng.randi_range(min_tx, max_tx)
		var ty := _rng.randi_range(min_ty, max_ty)
		if abs(tx - start_tx) < 6 and ty <= start_floor_ty + 2:
			continue
		var strict := attempt < 80
		var ch_sp := 6.0 if strict else 4.0
		var lt_sp := 7.0 if strict else 4.0
		var blocked := false
		for c in chambers:
			if Vector2(c["tx"] - tx, c["ty"] - ty).length() < ch_sp:
				blocked = true
				break
		if blocked:
			continue
		for l in loot_spots:
			var l_tile := GameConfig.world_to_tile(l["wx"], l["wy"] + 0.15)
			if Vector2(l_tile.x - tx, l_tile.y - ty).length() < lt_sp:
				blocked = true
				break
		if not blocked:
			return Vector2i(tx, ty)
	return Vector2i(_rng.randi_range(min_tx, max_tx), _rng.randi_range(min_ty, max_ty))


func _carve_chamber(comp_id: String, tx: int, ty: int) -> void:
	for dy in range(-1, 1):
		for dx in range(-1, 2):
			set_tile(tx + dx, ty + dy, TileType.TUNNEL)
	if comp_id == "jim":
		for dx in range(-1, 2):
			set_tile(tx + dx, ty - 2, TileType.BUNKER_WALL)
	chambers.append({
		"companion_id": comp_id,
		"tx": tx,
		"ty": ty,
		"rescued": false,
	})


func spawn_airdrop(day: int) -> Dictionary:
	var tx := _rng.randi_range(6, width - 7)
	for _attempt in range(25):
		var cand := _rng.randi_range(6, width - 7)
		if abs(cand - start_tx) >= 5:
			tx = cand
			break
	var spot := {
		"id": "airdrop_%d_%d" % [day, _rng.randi()],
		"wx": float(tx) + 0.5,
		"wy": 0.0,
		"kind": "airdrop",
		"opened": false,
		"parachute_wy": 10.0,
	}
	loot_spots.append(spot)
	return spot


func damage_tile(tx: int, ty: int, amount: float) -> Dictionary:
	var tile := get_tile(tx, ty)
	if not is_diggable(tx, ty):
		return {"broken": false, "tile": tile}
	tile_hp[ty][tx] -= amount
	if tile_hp[ty][tx] <= 0.0:
		set_tile(tx, ty, TileType.TUNNEL)
		return {"broken": true, "tile": tile}
	return {"broken": false, "tile": tile}


func damage_hatch(tx: int, ty: int, amount: float) -> bool:
	if get_tile(tx, ty) != TileType.HATCH_CLOSED:
		return false
	tile_hp[ty][tx] -= amount
	if tile_hp[ty][tx] <= 0.0:
		set_tile(tx, ty, TileType.TUNNEL)
		return true
	return false


func update_lighting(sources: Array[Dictionary]) -> void:
	for y in range(height):
		for x in range(width):
			if y <= surface_y:
				light[y][x] = 2
			elif light[y][x] == 2:
				light[y][x] = 1

	var all_sources: Array[Dictionary] = sources.duplicate()
	for ch in chambers:
		if not ch["rescued"]:
			var c_pos := GameConfig.tile_to_world_center(ch["tx"], ch["ty"])
			all_sources.append({"wx": c_pos.x, "wy": c_pos.y, "r": 3.5})
	for l in loot_spots:
		if l["kind"] == "buried_cache" and not l["opened"]:
			all_sources.append({"wx": l["wx"], "wy": l["wy"] + 0.4, "r": 2.4})

	for src in all_sources:
		var tile := GameConfig.world_to_tile(src["wx"], src["wy"])
		var r_f: float = src["r"]
		var r := int(ceil(r_f))
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var tx := tile.x + dx
				var ty := tile.y + dy
				if not in_bounds(tx, ty):
					continue
				if float(dx * dx + dy * dy) <= r_f * r_f:
					light[ty][tx] = 2


func _shuffle_array(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
