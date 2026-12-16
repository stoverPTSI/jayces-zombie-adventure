class_name WorldVisuals
extends Node3D

const TileType = GameConfig.TileType

var _factory: EntityFactory
var _world: WorldData

var _tile_mm: Dictionary = {} # TileType -> MultiMeshInstance3D
var _fog_mm: MultiMeshInstance3D
var _fog_dim_mm: MultiMeshInstance3D
var _crack_mm: MultiMeshInstance3D
var _hover_box: MeshInstance3D

var _landmark_root: Node3D
var _loot_root: Node3D
var _hatch_root: Node3D
var _fx_root: Node3D
var _skyline_root: Node3D

var _loot_nodes: Dictionary = {} # id -> Node3D
var _hatch_nodes: Dictionary = {} # Vector2i -> Node3D
var _chopper_node: Node3D
var _chopper_main_rotor: Node3D
var _chopper_tail_rotor: Node3D
var _helipad_light: OmniLight3D

var _sun_light: DirectionalLight3D
var _world_env: WorldEnvironment
var _sky_mat: ProceduralSkyMaterial
var _headlamp: OmniLight3D
var _muzzle_light: OmniLight3D
var _muzzle_timer := 0.0
var _beacon_lights: Array[OmniLight3D] = []

var _particles: Array[Dictionary] = []
var _slashes: Array[Dictionary] = []
var _particle_mesh: BoxMesh
var _slash_mesh: BoxMesh


func setup(world: WorldData, factory: EntityFactory) -> void:
	_world = world
	_factory = factory
	_build_environment()
	_build_skyline()
	_build_terrain_multimeshes()
	_build_hover_cursor()
	_build_beacon_lights()
	_rebuild_static_props()
	refresh_all_tiles()
	refresh_fog()


func reset_world(world: WorldData) -> void:
	_world = world
	_clear_particles()
	_rebuild_static_props()
	refresh_all_tiles()
	refresh_fog()


func _build_environment() -> void:
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color(0.11, 0.21, 0.36)
	_sky_mat.sky_horizon_color = Color(0.45, 0.56, 0.68)
	_sky_mat.ground_bottom_color = Color(0.05, 0.06, 0.09)
	_sky_mat.ground_horizon_color = Color(0.14, 0.16, 0.22)

	var sky := Sky.new()
	sky.sky_material = _sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_bloom = 0.25
	env.fog_enabled = true
	env.fog_light_color = Color(0.28, 0.34, 0.44)
	env.fog_density = 0.012

	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	add_child(_world_env)

	_sun_light = DirectionalLight3D.new()
	_sun_light.shadow_enabled = true
	_sun_light.light_energy = 1.4
	_sun_light.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	add_child(_sun_light)

	_headlamp = OmniLight3D.new()
	_headlamp.light_color = Color(1.0, 0.88, 0.62)
	_headlamp.light_energy = 2.6
	_headlamp.omni_range = 9.5
	_headlamp.omni_attenuation = 1.25
	add_child(_headlamp)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.78, 0.32)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 6.5
	add_child(_muzzle_light)

	_helipad_light = OmniLight3D.new()
	_helipad_light.light_color = Color(0.18, 1.0, 0.48)
	_helipad_light.light_energy = 0.0
	_helipad_light.omni_range = 10.0
	add_child(_helipad_light)

	_landmark_root = Node3D.new()
	_loot_root = Node3D.new()
	_hatch_root = Node3D.new()
	_fx_root = Node3D.new()
	_skyline_root = Node3D.new()
	add_child(_skyline_root)
	add_child(_landmark_root)
	add_child(_hatch_root)
	add_child(_loot_root)
	add_child(_fx_root)

	_particle_mesh = BoxMesh.new()
	_particle_mesh.size = Vector3(0.14, 0.14, 0.14)
	_slash_mesh = BoxMesh.new()
	_slash_mesh.size = Vector3(0.95, 0.12, 0.16)


func _build_beacon_lights() -> void:
	for i in range(2):
		var l := OmniLight3D.new()
		l.light_color = Color(0.35, 0.82, 1.0)
		l.light_energy = 0.0
		l.omni_range = 5.5
		add_child(l)
		_beacon_lights.append(l)


func _build_skyline() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.10, 0.15)
	mat.roughness = 0.95
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for i in range(42):
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		var bh := rng.randf_range(2.2, 6.8)
		var bw := rng.randf_range(1.8, 3.6)
		box.size = Vector3(bw, bh, 1.4)
		mi.mesh = box
		mi.material_override = mat
		mi.position = Vector3(float(i) * 3.1 - 4.0, bh * 0.5 - 1.2, -12.0 - rng.randf_range(0.0, 6.0))
		_skyline_root.add_child(mi)


func _build_terrain_multimeshes() -> void:
	var model_map := {
		TileType.GRASS: "res://assets/models/tile_grass.glb",
		TileType.DIRT: "res://assets/models/tile_dirt.glb",
		TileType.CLAY: "res://assets/models/tile_clay.glb",
		TileType.ROCK: "res://assets/models/tile_rock.glb",
		TileType.BUNKER_WALL: "res://assets/models/tile_bunker.glb",
		TileType.BEDROCK: "res://assets/models/tile_bedrock.glb",
		TileType.TUNNEL: "res://assets/models/tile_tunnel.glb",
	}
	var max_tiles := GameConfig.WORLD_W * GameConfig.WORLD_H
	for tt in model_map.keys():
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _factory.extract_mesh(model_map[tt])
		mm.instance_count = max_tiles
		mm.visible_instance_count = 0
		mmi.multimesh = mm
		add_child(mmi)
		_tile_mm[tt] = mmi

	# Unexplored pitch-dark underground fog-of-war
	var fog_mesh := QuadMesh.new()
	fog_mesh.size = Vector2(1.03, 1.03)
	var fog_mat := StandardMaterial3D.new()
	fog_mat.albedo_color = Color(0.015, 0.02, 0.035, 1.0)
	fog_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fog_mesh.material = fog_mat
	_fog_mm = _make_quad_mm(fog_mesh, max_tiles, 0.64)

	# Explored-but-dim underground overlay
	var dim_mesh := QuadMesh.new()
	dim_mesh.size = Vector2(1.02, 1.02)
	var dim_mat := StandardMaterial3D.new()
	dim_mat.albedo_color = Color(0.02, 0.03, 0.06, 0.56)
	dim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dim_mesh.material = dim_mat
	_fog_dim_mm = _make_quad_mm(dim_mesh, max_tiles, 0.63)

	# Cracking damage overlay
	var crack_mesh := QuadMesh.new()
	crack_mesh.size = Vector2(0.88, 0.88)
	var crack_mat := StandardMaterial3D.new()
	crack_mat.albedo_color = Color(0.05, 0.03, 0.02, 0.58)
	crack_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crack_mesh.material = crack_mat
	_crack_mm = _make_quad_mm(crack_mesh, 128, 0.62)


func _make_quad_mm(mesh: Mesh, capacity: int, z_pos: float) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	mmi.multimesh = mm
	mmi.position.z = z_pos
	add_child(mmi)
	return mmi


func _build_hover_cursor() -> void:
	_hover_box = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.04, 1.04, 1.24)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.18, 0.34)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.82, 0.18)
	mat.emission_energy_multiplier = 1.4
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	box.material = mat
	_hover_box.mesh = box
	_hover_box.visible = false
	add_child(_hover_box)


func _rebuild_static_props() -> void:
	for child in _landmark_root.get_children():
		child.queue_free()
	for child in _loot_root.get_children():
		child.queue_free()
	for child in _hatch_root.get_children():
		child.queue_free()
	_loot_nodes.clear()
	_hatch_nodes.clear()
	_chopper_node = null

	var lm_models := {
		"house": "res://assets/models/prop_house.glb",
		"car": "res://assets/models/prop_car.glb",
		"tree": "res://assets/models/prop_tree.glb",
		"lamp": "res://assets/models/prop_lamp.glb",
		"helipad": "res://assets/models/prop_helipad.glb",
	}
	for lm in _world.landmarks:
		var ps := _factory.load_scene(lm_models[lm["kind"]])
		if ps == null:
			continue
		var inst := ps.instantiate() as Node3D
		var wx := float(lm["tx"]) + 0.5
		var wz := -0.35 if lm["kind"] == "helipad" else -1.55
		inst.position = Vector3(wx, 0.0, wz)
		_landmark_root.add_child(inst)

	# Rescue Helicopter (hidden until Day 7 Extraction active)
	var heli_ps := _factory.load_scene("res://assets/models/prop_chopper.glb")
	if heli_ps != null:
		_chopper_node = heli_ps.instantiate() as Node3D
		_chopper_node.position = Vector3(float(_world.helipad_tx) + 0.5, 2.8, 0.0)
		_chopper_node.visible = false
		_landmark_root.add_child(_chopper_node)
		_chopper_main_rotor = _chopper_node.find_child("MainRotor", true, false) as Node3D
		_chopper_tail_rotor = _chopper_node.find_child("TailRotor", true, false) as Node3D

	for loot in _world.loot_spots:
		_spawn_loot_node(loot)

	_sync_hatches()


func _spawn_loot_node(loot: Dictionary) -> void:
	var path := "res://assets/models/prop_crate.glb"
	if loot["kind"] == "airdrop":
		path = "res://assets/models/prop_airdrop.glb"
	elif loot["kind"] == "buried_cache":
		path = "res://assets/models/prop_chest.glb"
	var ps := _factory.load_scene(path)
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	var wy: float = loot["parachute_wy"] if loot["parachute_wy"] > -50.0 else loot["wy"]
	inst.position = Vector3(loot["wx"], wy, 0.0)
	_loot_root.add_child(inst)
	_loot_nodes[loot["id"]] = inst


func refresh_all_tiles() -> void:
	var counts := {}
	for tt in _tile_mm.keys():
		counts[tt] = 0

	var crack_count := 0
	for y in range(_world.height):
		for x in range(_world.width):
			var t := _world.get_tile(x, y)
			if _tile_mm.has(t):
				var idx: int = counts[t]
				var mm: MultiMesh = _tile_mm[t].multimesh
				var pos := GameConfig.tile_to_world_center(x, y)
				mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, pos))
				counts[t] = idx + 1
			# HATCH_CLOSED / HATCH_OPEN also get a tunnel backing so shaft stays lined
			elif t == TileType.HATCH_CLOSED or t == TileType.HATCH_OPEN:
				var idx2: int = counts[TileType.TUNNEL]
				var mm2: MultiMesh = _tile_mm[TileType.TUNNEL].multimesh
				mm2.set_instance_transform(idx2, Transform3D(Basis.IDENTITY, GameConfig.tile_to_world_center(x, y)))
				counts[TileType.TUNNEL] = idx2 + 1

			if _world.is_diggable(x, y):
				var hp: float = _world.tile_hp[y][x]
				var mhp: float = _world.max_hp[y][x]
				if hp < mhp and crack_count < 128:
					var pct := clampf(1.0 - hp / mhp, 0.1, 1.0)
					var c_pos := GameConfig.tile_to_world_center(x, y)
					var basis := Basis.IDENTITY.scaled(Vector3(pct, pct, 1.0))
					_crack_mm.multimesh.set_instance_transform(crack_count, Transform3D(basis, Vector3(c_pos.x, c_pos.y, 0.0)))
					crack_count += 1

	for tt in _tile_mm.keys():
		_tile_mm[tt].multimesh.visible_instance_count = counts[tt]
	_crack_mm.multimesh.visible_instance_count = crack_count
	_sync_hatches()


func _sync_hatches() -> void:
	var seen := {}
	var hatch_ps := _factory.load_scene("res://assets/models/prop_hatch.glb")
	for x in range(_world.width):
		var t := _world.get_tile(x, _world.surface_y)
		if t == TileType.HATCH_CLOSED or t == TileType.HATCH_OPEN:
			var key := Vector2i(x, _world.surface_y)
			seen[key] = true
			var node: Node3D = _hatch_nodes.get(key, null)
			if node == null and hatch_ps != null:
				node = hatch_ps.instantiate() as Node3D
				node.position = Vector3(float(x) + 0.02, -0.08, 0.0)
				_hatch_root.add_child(node)
				_hatch_nodes[key] = node
			if node != null:
				node.rotation.z = 1.25 if t == TileType.HATCH_OPEN else 0.0
	for k in _hatch_nodes.keys():
		if not seen.has(k):
			_hatch_nodes[k].queue_free()
			_hatch_nodes.erase(k)


func refresh_fog() -> void:
	var dark_idx := 0
	var dim_idx := 0
	var fog_mm := _fog_mm.multimesh
	var dim_mm := _fog_dim_mm.multimesh

	for y in range(_world.height):
		for x in range(_world.width):
			var lv: int = _world.light[y][x]
			if lv == 0:
				var pos := GameConfig.tile_to_world_center(x, y)
				fog_mm.set_instance_transform(dark_idx, Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y, 0.0)))
				dark_idx += 1
			elif lv == 1:
				var pos2 := GameConfig.tile_to_world_center(x, y)
				dim_mm.set_instance_transform(dim_idx, Transform3D(Basis.IDENTITY, Vector3(pos2.x, pos2.y, 0.0)))
				dim_idx += 1

	fog_mm.visible_instance_count = dark_idx
	dim_mm.visible_instance_count = dim_idx


func update_frame(
	dt: float,
	elapsed: float,
	day_time: float,
	player_pos: Vector3,
	extraction_active: bool,
	hover_tile: Vector2i,
	hover_valid: bool,
) -> void:
	# Day/night sky & directional sun/moon lighting
	var is_night := day_time >= 0.65
	var is_dusk := day_time >= 0.52 and day_time < 0.65
	if is_night:
		_sky_mat.sky_top_color = Color(0.03, 0.03, 0.08)
		_sky_mat.sky_horizon_color = Color(0.14, 0.06, 0.15)
		_sun_light.light_color = Color(0.75, 0.32, 0.36)
		_sun_light.light_energy = 0.42
		_world_env.environment.ambient_light_energy = 0.22
	elif is_dusk:
		_sky_mat.sky_top_color = Color(0.12, 0.16, 0.28)
		_sky_mat.sky_horizon_color = Color(0.78, 0.36, 0.14)
		_sun_light.light_color = Color(1.0, 0.62, 0.32)
		_sun_light.light_energy = 1.05
		_world_env.environment.ambient_light_energy = 0.36
	else:
		_sky_mat.sky_top_color = Color(0.12, 0.26, 0.48)
		_sky_mat.sky_horizon_color = Color(0.52, 0.64, 0.78)
		_sun_light.light_color = Color(1.0, 0.96, 0.88)
		_sun_light.light_energy = 1.45
		_world_env.environment.ambient_light_energy = 0.52

	var arc := (day_time - 0.65) / 0.35 if is_night else day_time / 0.65
	_sun_light.rotation_degrees = Vector3(-35.0 - sin(arc * PI) * 28.0, lerpf(-55.0, 55.0, arc), 0.0)

	# Player headlamp positioned toward camera (+Z) so Jayce's bright silhouette is cleanly front-lit
	_headlamp.light_color = Color(1.0, 0.97, 0.92)
	_headlamp.omni_range = 11.0
	_headlamp.position = Vector3(player_pos.x, player_pos.y + 0.95, 2.35)
	_headlamp.light_energy = 3.6 if player_pos.y < 0.2 else (2.4 if is_night else 1.0)

	# Muzzle light fade
	if _muzzle_timer > 0.0:
		_muzzle_timer -= dt
		_muzzle_light.light_energy = maxf(0.0, (_muzzle_timer / 0.07) * 4.5)
	else:
		_muzzle_light.light_energy = 0.0

	# Nearby unrescued chamber warm beacon lights (max 2 for WebGL2)
	var unrescued: Array[Dictionary] = []
	for ch in _world.chambers:
		if not ch["rescued"]:
			var cpos := GameConfig.tile_to_world_center(ch["tx"], ch["ty"])
			unrescued.append({"pos": cpos, "dist": cpos.distance_to(player_pos)})
	unrescued.sort_custom(func(a, b): return a["dist"] < b["dist"])
	for i in range(_beacon_lights.size()):
		if i < unrescued.size():
			_beacon_lights[i].position = unrescued[i]["pos"] + Vector3(0.0, 0.2, 1.2)
			_beacon_lights[i].light_energy = 1.6 + sin(elapsed * 4.0) * 0.4
		else:
			_beacon_lights[i].light_energy = 0.0

	# Extraction chopper & green helipad beacon
	if _chopper_node != null:
		_chopper_node.visible = extraction_active
		if extraction_active:
			_chopper_node.position = Vector3(float(_world.helipad_tx) + 0.5, 2.75 + sin(elapsed * 3.0) * 0.16, 0.0)
			if _chopper_main_rotor != null:
				_chopper_main_rotor.rotation.y += dt * 24.0
			if _chopper_tail_rotor != null:
				_chopper_tail_rotor.rotation.z += dt * 32.0
	_helipad_light.position = Vector3(float(_world.helipad_tx) + 0.5, 1.4, 1.2)
	_helipad_light.light_energy = (2.6 + sin(elapsed * 6.0) * 1.1) if extraction_active else 0.0

	# Sync loot positions & visibility (including airdrops added after day 1)
	for loot in _world.loot_spots:
		if not _loot_nodes.has(loot["id"]):
			_spawn_loot_node(loot)
		var node: Node3D = _loot_nodes.get(loot["id"], null)
		if node == null:
			continue
		if loot["opened"]:
			node.visible = false
			continue
		var lt := GameConfig.world_to_tile(loot["wx"], loot["wy"] + 0.15)
		var vis := true
		if lt.y > _world.surface_y:
			vis = _world.light[lt.y][lt.x] > 0
		node.visible = vis
		if loot["parachute_wy"] > -50.0:
			node.position = Vector3(loot["wx"], loot["parachute_wy"], 0.0)
		else:
			node.position = Vector3(loot["wx"], loot["wy"], 0.0)
			var chute := node.find_child("Parachute", true, false) as Node3D
			if chute != null:
				chute.visible = false

	# Hover tile cursor
	if hover_valid and _world.is_diggable(hover_tile.x, hover_tile.y):
		_hover_box.visible = true
		_hover_box.position = GameConfig.tile_to_world_center(hover_tile.x, hover_tile.y)
	else:
		_hover_box.visible = false

	_update_particles(dt)


func trigger_muzzle_flash(wx: float, wy: float, angle: float) -> void:
	_muzzle_light.position = Vector3(wx, wy, 0.9)
	_muzzle_light.light_energy = 4.5
	_muzzle_timer = 0.07
	for _i in range(5):
		var a := angle + randf_range(-0.35, 0.35)
		var spd := randf_range(3.0, 6.5)
		_spawn_particle(
			Vector3(wx, wy, 0.15),
			Vector3(cos(a) * spd, sin(a) * spd, randf_range(-0.6, 0.6)),
			Color(1.0, 0.85, 0.25),
			0.14,
			0.0,
			0.75,
		)


func spawn_dirt(wx: float, wy: float, color: Color, count: int = 6) -> void:
	for _i in range(count):
		var a := randf_range(0.0, TAU)
		var spd := randf_range(1.2, 3.6)
		_spawn_particle(
			Vector3(wx, wy, 0.55),
			Vector3(cos(a) * spd, sin(a) * spd + 1.5, randf_range(0.2, 1.4)),
			color,
			0.45,
			9.5,
			1.0,
		)


func spawn_blood(wx: float, wy: float, count: int = 6) -> void:
	for i in range(count):
		var a := randf_range(0.0, TAU)
		var spd := randf_range(1.4, 4.0)
		var c := Color(0.65, 0.06, 0.06) if i % 3 == 0 else Color(0.90, 0.12, 0.12)
		_spawn_particle(
			Vector3(wx, wy, 0.25),
			Vector3(cos(a) * spd, sin(a) * spd + 1.2, randf_range(-0.5, 0.9)),
			c,
			0.38,
			9.0,
			0.85,
		)


func spawn_flare_smoke(wx: float, wy: float) -> void:
	_spawn_particle(
		Vector3(wx + randf_range(-0.2, 0.2), wy, 0.1),
		Vector3(randf_range(-0.5, 0.5), randf_range(1.2, 2.4), randf_range(-0.2, 0.2)),
		Color(0.24, 0.95, 0.48),
		1.05,
		-0.5,
		1.5,
	)


func spawn_slash(wx: float, wy: float, angle: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.mesh = _slash_mesh
	mi.material_override = mat
	mi.position = Vector3(wx + cos(angle) * 0.6, wy + sin(angle) * 0.6, 0.2)
	mi.rotation.z = angle
	_fx_root.add_child(mi)
	_slashes.append({"node": mi, "mat": mat, "life": 0.14, "max": 0.14})


func _spawn_particle(pos: Vector3, vel: Vector3, color: Color, life: float, grav: float, scale_v: float) -> void:
	if _particles.size() > 140:
		return
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	mi.mesh = _particle_mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3.ONE * scale_v
	_fx_root.add_child(mi)
	_particles.append({"node": mi, "vel": vel, "grav": grav, "life": life, "max": life})


func _update_particles(dt: float) -> void:
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		p["life"] -= dt
		if p["life"] <= 0.0:
			p["node"].queue_free()
			_particles.remove_at(i)
			continue
		p["vel"].y -= p["grav"] * dt
		p["node"].position += p["vel"] * dt
		var s := clampf(p["life"] / p["max"], 0.1, 1.0)
		p["node"].scale = Vector3.ONE * s

	for i in range(_slashes.size() - 1, -1, -1):
		var s: Dictionary = _slashes[i]
		s["life"] -= dt
		if s["life"] <= 0.0:
			s["node"].queue_free()
			_slashes.remove_at(i)
			continue
		var alpha := clampf(s["life"] / s["max"], 0.0, 1.0)
		s["mat"].albedo_color.a = alpha


func _clear_particles() -> void:
	for p in _particles:
		p["node"].queue_free()
	for s in _slashes:
		s["node"].queue_free()
	_particles.clear()
	_slashes.clear()
