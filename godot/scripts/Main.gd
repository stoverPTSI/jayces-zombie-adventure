extends Node3D

const TileType = GameConfig.TileType

enum Phase { TITLE, PLAYING, PAUSED, VICTORY, GAMEOVER }

var _world: WorldData
var _visuals: WorldVisuals
var _factory: EntityFactory
var _sfx: SoundFX
var _camera: Camera3D

# Player state
var _p_rig: Dictionary
var _px := 60.5
var _py := -4.0
var _pvx := 0.0
var _pvy := 0.0
var _pfacing := 1
var _p_on_ground := false
var _p_in_tunnel := false
var _p_hp := 100.0
var _p_max_hp := 100.0
var _p_hunger := 100.0
var _p_max_hunger := 100.0
var _p_ammo := 0
var _p_food := 1
var _p_medkits := 1
var _p_wood := 2
var _unlocked_weapons: Dictionary = {"shovel": true}
var _active_weapon := "shovel"
var _magazines := {"shovel": 0, "axe": 0, "sword": 0, "pistol": 12, "shotgun": 6, "rifle": 30}
var _attack_timer := 0.0
var _reload_timer := 0.0
var _reloading_weapon := ""
var _invuln_timer := 0.0
var _walk_anim := 0.0
var _swing_anim := 0.0
var _max_depth_m := 0

# Game state
var _phase: Phase = Phase.TITLE
var _day := 1
var _day_time := 0.08
var _endless_mode := false
var _extraction_active := false
var _extraction_progress := 0.0
var _squad_order := "follow"
var _kills := 0
var _shake := 0.0
var _elapsed := 0.0
var _spawn_timer := 2.0
var _dusk_alerted := false
var _night_alerted := false

var _companions: Array[Dictionary] = []
var _zombies: Array[Dictionary] = []
var _projectiles: Array[Dictionary] = []
var _floating_texts: Array[Dictionary] = []
var _toasts: Array[Dictionary] = []

var _mouse_down_l := false
var _mouse_down_r := false
var _mouse_world := Vector2.ZERO
var _save_data := {"best_days": 0, "best_kills": 0, "best_depth": 0, "extracted_count": 0}

var _proj_mesh: SphereMesh
var _entity_root: Node3D
var _proj_root: Node3D

# UI nodes
var _ui_layer: CanvasLayer
var _screen_draw: Control
var _hud_container: Control
var _modal_backdrop: ColorRect
var _modal_box: PanelContainer
var _lbl_player_title: Label
var _bar_hp: ProgressBar
var _lbl_hp: Label
var _bar_hunger: ProgressBar
var _lbl_hunger: Label
var _btn_food: Button
var _btn_med: Button
var _lbl_resources: Label
var _lbl_day: Label
var _lbl_phase: Label
var _bar_day: ProgressBar
var _lbl_extract: Label
var _lbl_power: Label
var _btn_order: Button
var _squad_rows: Array[Dictionary] = []
var _btn_mute: Button
var _btn_touch: Button
var _btn_prompt: Button
var _lbl_toasts: Label
var _slot_buttons: Array[Dictionary] = []
var _lbl_hint: Label
var _hud_refresh_acc := 0.0
var _touch_controls: TouchControls
var _vitals_panel: PanelContainer
var _center_panel: PanelContainer
var _right_vbox: VBoxContainer
var _hotbar_panel: PanelContainer
var _touch_hover_tile := Vector2i(-1, -1)
var _touch_hover_valid := false


func _ready() -> void:
	_load_save()

	_factory = EntityFactory.new()
	add_child(_factory)

	_sfx = SoundFX.new()
	add_child(_sfx)

	_entity_root = Node3D.new()
	_proj_root = Node3D.new()
	add_child(_entity_root)
	add_child(_proj_root)

	_proj_mesh = SphereMesh.new()
	_proj_mesh.radius = 0.08
	_proj_mesh.height = 0.16

	_camera = Camera3D.new()
	_camera.fov = 42.0
	_camera.near = 0.2
	_camera.far = 140.0
	_camera.position = Vector3(60.5, -2.0, 14.5)
	add_child(_camera)

	_world = WorldData.new()
	_visuals = WorldVisuals.new()
	add_child(_visuals)
	_visuals.setup(_world, _factory)

	_build_ui()
	_init_run_entities()
	_set_phase(Phase.TITLE)


func _init_run_entities() -> void:
	for ch in _entity_root.get_children():
		ch.queue_free()
	for ch in _proj_root.get_children():
		ch.queue_free()
	_companions.clear()
	_zombies.clear()
	_projectiles.clear()
	_floating_texts.clear()
	_toasts.clear()

	_px = float(_world.start_tx) + 0.5
	_py = float(_world.surface_y - _world.start_floor_ty)
	_pvx = 0.0
	_pvy = 0.0
	_pfacing = 1
	_p_on_ground = false
	_p_in_tunnel = true

	_p_hp = 100.0
	_p_max_hp = 100.0
	_p_hunger = 100.0
	_p_max_hunger = 100.0
	_p_ammo = 0
	_p_food = 1
	_p_medkits = 1
	_p_wood = 2
	_unlocked_weapons = {"shovel": true}
	_active_weapon = "shovel"
	_magazines = {"shovel": 0, "axe": 0, "sword": 0, "pistol": 12, "shotgun": 6, "rifle": 30}
	_attack_timer = 0.0
	_reload_timer = 0.0
	_reloading_weapon = ""
	_invuln_timer = 0.0
	_walk_anim = 0.0
	_swing_anim = 0.0
	_max_depth_m = 0

	_day = 1
	_day_time = 0.08
	_endless_mode = false
	_extraction_active = false
	_extraction_progress = 0.0
	_squad_order = "follow"
	_kills = 0
	_shake = 0.0
	_spawn_timer = 2.0
	_dusk_alerted = false
	_night_alerted = false

	_p_rig = _factory.spawn_character_rig("res://assets/models/char_jayce.glb", "shovel", Color(0.72, 0.97, 1.0, 1.0), 0.028)
	_p_rig["root"].position = Vector3(_px, _py, 0.22)
	_entity_root.add_child(_p_rig["root"])

	for ch_data in _world.chambers:
		var cid: String = ch_data["companion_id"]
		var prof: Dictionary = GameConfig.COMPANION_PROFILES[cid]
		var c_pos := Vector3(float(ch_data["tx"]) + 0.5, float(_world.surface_y - ch_data["ty"]) - 1.0, 0.22)
		var rig := _factory.spawn_character_rig(prof["model"], prof["start_weapon"], Color(0.32, 0.80, 1.0, 1.0), 0.020)
		rig["root"].position = c_pos
		_entity_root.add_child(rig["root"])
		_companions.append({
			"id": cid,
			"profile": prof,
			"rig": rig,
			"x": c_pos.x,
			"y": c_pos.y,
			"vx": 0.0,
			"vy": 0.0,
			"facing": 1,
			"rescued": false,
			"downed": false,
			"downed_timer": 35.0,
			"hp": prof["max_hp"],
			"max_hp": prof["max_hp"],
			"weapon": prof["start_weapon"],
			"attack_timer": 0.0,
			"medic_timer": 7.0,
			"swing_anim": 0.0,
			"walk_anim": 0.0,
			"hold_x": c_pos.x,
			"hold_y": c_pos.y,
		})

	# 5 randomized initial surface zombies away from start
	var initial_xs: Array[int] = []
	for _i in range(5):
		for _attempt in range(50):
			var tx := randi_range(6, GameConfig.WORLD_W - 7)
			if abs(tx - _world.start_tx) < 12:
				continue
			var close := false
			for ex in initial_xs:
				if abs(ex - tx) < 8:
					close = true
					break
			if not close:
				initial_xs.append(tx)
				_spawn_zombie("walker", float(tx) + 0.5, 0.0)
				break

	_camera.position = Vector3(_px, _py + 1.2, 14.5)
	_clamp_camera()
	_update_lighting()
	_visuals.refresh_fog()


func _start_new_run() -> void:
	_world = WorldData.new()
	_visuals.reset_world(_world)
	_init_run_entities()
	_set_phase(Phase.PLAYING)
	_add_toast("Start digging! Rescue Shane, Dad & Jim below!", Color(0.99, 0.90, 0.54))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not _touch_controls.enabled:
		_touch_controls.enabled = true
		_refresh_hud(true)

	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = event.keycode
		if kc == KEY_ESCAPE:
			if _phase == Phase.PLAYING:
				_set_phase(Phase.PAUSED)
			elif _phase == Phase.PAUSED:
				_set_phase(Phase.PLAYING)
			return
		if kc == KEY_M:
			_sfx.toggle_mute()
			_refresh_hud(true)
			return
		if _phase != Phase.PLAYING:
			return
		if kc >= KEY_1 and kc <= KEY_6:
			_select_slot(kc - KEY_1)
		elif kc == KEY_R:
			_start_reload()
		elif kc == KEY_G:
			_trigger_food()
		elif kc == KEY_H:
			_trigger_medkit()
		elif kc == KEY_F:
			_toggle_squad_order()
		elif kc == KEY_E:
			_handle_interact()
	elif event is InputEventMouseButton:
		if _phase != Phase.PLAYING:
			return
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _touch_controls.enabled and _touch_controls.has_active_world_or_pad_touch():
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_down_l = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_down_r = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_cycle_weapon(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_cycle_weapon(1)


func _process(delta: float) -> void:
	var dt := minf(0.05, delta)
	_elapsed += dt
	_update_mouse_world()
	_sync_touch_exclusions()

	if _phase == Phase.PLAYING:
		_update_game(dt)

	var hover := _get_hover_tile()
	var show_tile: Vector2i = _touch_hover_tile if _touch_hover_valid else hover["tile"]
	var show_valid: bool = _phase == Phase.PLAYING and (_touch_hover_valid or (not _touch_controls.enabled and bool(hover["in_range"])))
	_visuals.update_frame(
		dt,
		_elapsed,
		_day_time,
		Vector3(_px, _py, 0.0),
		_extraction_active,
		show_tile,
		show_valid,
	)
	_screen_draw.queue_redraw()


func _update_game(dt: float) -> void:
	for i in range(_toasts.size() - 1, -1, -1):
		_toasts[i]["ttl"] -= dt
		if _toasts[i]["ttl"] <= 0.0:
			_toasts.remove_at(i)

	for i in range(_floating_texts.size() - 1, -1, -1):
		var ft: Dictionary = _floating_texts[i]
		ft["life"] -= dt
		if ft["life"] <= 0.0:
			_floating_texts.remove_at(i)
			continue
		ft["wy"] += 1.05 * dt

	# Day/night cycle
	_day_time += dt / GameConfig.DAY_LENGTH_SEC
	if _day_time >= 0.52 and not _dusk_alerted:
		_dusk_alerted = true
		_sfx.play("alert")
		_add_toast("Dusk approaching! Get underground or seal hatches!", Color(0.99, 0.73, 0.45))
	if _day_time >= 0.65 and not _night_alerted:
		_night_alerted = true
		_sfx.play("alert")
		_add_toast("BLOOD NIGHT! Zombie horde surging above!", Color(0.97, 0.44, 0.44))
	if _day_time >= 1.0:
		_day_time -= 1.0
		_day += 1
		_dusk_alerted = false
		_night_alerted = false
		_on_new_day()

	# Airdrop parachute descent
	for loot in _world.loot_spots:
		if not loot["opened"] and loot["parachute_wy"] > -50.0:
			loot["parachute_wy"] -= 1.35 * dt
			if loot["parachute_wy"] <= loot["wy"]:
				loot["parachute_wy"] = -999.0

	_update_player(dt)
	_handle_player_actions(dt)

	# Extraction zone check
	if _extraction_active:
		var h_wx := float(_world.helipad_tx) + 0.5
		if randf() < 0.35:
			_visuals.spawn_flare_smoke(h_wx, 0.25)
		if Vector2(_px - h_wx, _py).length() <= 2.7 and absf(_py) < 1.3:
			_extraction_progress += dt
			if _extraction_progress >= 15.0:
				_handle_victory()
				return
		else:
			_extraction_progress = maxf(0.0, _extraction_progress - dt * 0.4)

	_update_companions(dt)
	_update_zombie_spawns(dt)
	_update_zombies(dt)
	_update_projectiles(dt)

	_shake = maxf(0.0, _shake - dt * 0.65)
	var target_cam := Vector3(_px, _py + 0.9, 14.5)
	_camera.position.x = lerpf(_camera.position.x, target_cam.x, minf(1.0, dt * 8.0))
	_camera.position.y = lerpf(_camera.position.y, target_cam.y, minf(1.0, dt * 8.0))
	_clamp_camera()
	if _shake > 0.0:
		_camera.position.x += randf_range(-_shake, _shake)
		_camera.position.y += randf_range(-_shake, _shake)

	_update_lighting()

	if _p_hp <= 0.0:
		_handle_gameover()
		return

	_hud_refresh_acc += dt
	if _hud_refresh_acc >= 0.08:
		_hud_refresh_acc = 0.0
		_refresh_hud(false)


func _on_new_day() -> void:
	_world.spawn_airdrop(_day)
	_sfx.play("loot")
	_add_toast("Day %d Dawn! Supply airdrop spotted on the surface!" % _day, Color(0.22, 0.74, 0.97))
	if _day >= 7 and not _endless_mode and not _extraction_active:
		_extraction_active = true
		_extraction_progress = 0.0
		_sfx.play("rescue")
		_add_toast("DAY 7 EXTRACTION! Follow the green EXTRACT beacon to the Helipad!", Color(0.29, 0.87, 0.50))


func _update_player(dt: float) -> void:
	_attack_timer = maxf(0.0, _attack_timer - dt)
	_invuln_timer = maxf(0.0, _invuln_timer - dt)
	_swing_anim = maxf(0.0, _swing_anim - dt)

	if _reload_timer > 0.0 and _reloading_weapon != "":
		_reload_timer -= dt
		if _reload_timer <= 0.0:
			var def: Dictionary = GameConfig.WEAPONS[_reloading_weapon]
			var mag_size: int = def["mag_size"]
			var needed: int = mag_size - _magazines[_reloading_weapon]
			var load_amt: int = mini(needed, _p_ammo)
			_magazines[_reloading_weapon] += load_amt
			_p_ammo -= load_amt
			_reload_timer = 0.0
			_reloading_weapon = ""

	var in_l := Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var in_r := Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var in_u := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var in_d := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var in_jump := Input.is_key_pressed(KEY_SPACE) or _touch_controls.jump_held
	var jv := _touch_controls.move_vec

	var move_x := (1.0 if in_r else 0.0) - (1.0 if in_l else 0.0)
	if absf(jv.x) > 0.18:
		move_x = jv.x
	var climb_up := in_u or in_jump or jv.y > 0.20
	var climb_down := in_d or jv.y < -0.20
	var want_jump := in_jump or in_u or jv.y > 0.65

	var moving := absf(move_x) > 0.05 or climb_up or climb_down
	_p_hunger = maxf(0.0, _p_hunger - (0.52 if moving else 0.28) * dt)
	if _p_hunger <= 0.0:
		_p_hp = maxf(0.0, _p_hp - 1.8 * dt)

	var hungry_fac := 0.78 if _p_hunger < 20.0 else 1.0
	var move_spd := 5.2 * hungry_fac
	_pvx = move_x * move_spd
	if _touch_controls.enabled:
		if absf(move_x) > 0.15:
			_pfacing = 1 if move_x > 0.0 else -1
	else:
		_pfacing = 1 if _mouse_world.x >= _px else -1

	var t_body := GameConfig.world_to_tile(_px, _py + 0.35)
	var t_feet := GameConfig.world_to_tile(_px, _py + 0.08)
	var t_head := GameConfig.world_to_tile(_px, _py + 0.80)
	var climbable := (
		_world.is_climbable(t_body.x, t_body.y)
		or _world.is_climbable(t_feet.x, t_feet.y)
		or _world.is_climbable(t_head.x, t_head.y)
	)
	_p_in_tunnel = climbable

	if climbable:
		var climb_spd := 4.6 * hungry_fac
		if climb_up:
			_pvy = climb_spd
		elif climb_down:
			_pvy = -climb_spd
		else:
			_pvy *= 0.65
			if absf(_pvy) < 0.25:
				_pvy = 0.0
	else:
		if want_jump and _p_on_ground:
			_pvy = 9.8
			_p_on_ground = false
		_pvy = maxf(-16.5, _pvy - 25.6 * dt)

	var res := _move_body(_px, _py, _pvx, _pvy, 0.28, 0.88, dt, true)
	_px = res["x"]
	_py = res["y"]
	_pvx = res["vx"]
	_pvy = res["vy"]
	_p_on_ground = res["on_ground"]

	if _p_in_tunnel and _pvy > 0.0:
		var cur_t := GameConfig.world_to_tile(_px, _py + 0.08)
		if _world.get_tile(cur_t.x, cur_t.y) == TileType.SKY and _py < 0.0 and _py > -0.35:
			_py = 0.0

	var is_anim_moving := absf(_pvx) > 0.3 or (climbable and absf(_pvy) > 0.3)
	if is_anim_moving:
		_walk_anim += dt * 10.0

	var depth_tiles := maxi(0, GameConfig.world_to_tile(_px, _py + 0.1).y - _world.surface_y)
	_max_depth_m = maxi(_max_depth_m, depth_tiles * 2)

	_p_rig["root"].position = Vector3(_px, _py, 0.22)
	_factory.equip_weapon(_p_rig, _active_weapon)
	_factory.animate_rig(_p_rig, _pfacing, _walk_anim, is_anim_moving, _swing_anim, false, false, false, false, dt)


func _move_body(
	x: float,
	y: float,
	vx: float,
	vy: float,
	half_w: float,
	height: float,
	dt: float,
	friendly: bool,
) -> Dictionary:
	x += vx * dt
	var ty_top := GameConfig.world_to_tile(x, y + height - 0.08).y
	var ty_bot := GameConfig.world_to_tile(x, y + 0.08).y
	var min_ty := mini(ty_top, ty_bot)
	var max_ty := maxi(ty_top, ty_bot)

	if vx > 0.0:
		var rtx := int(floor(x + half_w))
		for ty in range(min_ty, max_ty + 1):
			var blocked := (not _world.is_passable_for_friendly(rtx, ty)) if friendly else _world.is_solid_for_zombie(rtx, ty)
			if blocked:
				x = float(rtx) - half_w - 0.005
				vx = 0.0
				break
	elif vx < 0.0:
		var ltx := int(floor(x - half_w))
		for ty in range(min_ty, max_ty + 1):
			var blocked := (not _world.is_passable_for_friendly(ltx, ty)) if friendly else _world.is_solid_for_zombie(ltx, ty)
			if blocked:
				x = float(ltx + 1) + half_w + 0.005
				vx = 0.0
				break

	x = clampf(x, 1.0 + half_w, float(_world.width - 1) - half_w)

	y += vy * dt
	var on_ground := false
	var min_tx := int(floor(x - half_w + 0.06))
	var max_tx := int(floor(x + half_w - 0.06))

	if vy <= 0.0:
		var foot_ty := GameConfig.world_to_tile(x, y - 0.01).y
		for tx in range(min_tx, max_tx + 1):
			var blocked := (not _world.is_passable_for_friendly(tx, foot_ty)) if friendly else _world.is_solid_for_zombie(tx, foot_ty)
			if blocked:
				y = float(_world.surface_y - foot_ty)
				vy = 0.0
				on_ground = true
				break
	else:
		var head_ty := GameConfig.world_to_tile(x, y + height).y
		for tx in range(min_tx, max_tx + 1):
			var blocked := (not _world.is_passable_for_friendly(tx, head_ty)) if friendly else _world.is_solid_for_zombie(tx, head_ty)
			if blocked:
				y = float(_world.surface_y - head_ty - 1) - height - 0.005
				vy = 0.0
				break

	return {"x": x, "y": y, "vx": vx, "vy": vy, "on_ground": on_ground}


func _handle_player_actions(dt: float) -> void:
	_touch_hover_valid = false

	# 1. Direct finger tap/drag on the 3D world (iPad / touch)
	if _touch_controls.world_touch_active:
		var touch_world := _screen_to_world(_touch_controls.world_touch_pos)
		var t_tile := GameConfig.world_to_tile(touch_world.x, touch_world.y)
		var t_center := GameConfig.tile_to_world_center(t_tile.x, t_tile.y)
		var t_dist := Vector2(t_center.x - _px, t_center.y - (_py + 0.45)).length()
		if _world.is_diggable(t_tile.x, t_tile.y) and t_dist <= 3.1:
			_touch_hover_tile = t_tile
			_touch_hover_valid = true
			_pfacing = 1 if t_center.x >= _px else -1
			_perform_dig(t_tile.x, t_tile.y, dt, _get_best_dig_power())
			return
		var t_ang := atan2(touch_world.y - (_py + 0.45), touch_world.x - _px)
		_pfacing = 1 if touch_world.x >= _px else -1
		_perform_attack(t_ang, true)
		return

	# 2. Dedicated DIG touch button (directional dig based on thumbstick)
	if _touch_controls.dig_held:
		var dtile := _pick_directional_dig_tile()
		if dtile.x >= 0:
			_touch_hover_tile = dtile
			_touch_hover_valid = true
			var d_center := GameConfig.tile_to_world_center(dtile.x, dtile.y)
			if absf(d_center.x - _px) > 0.15:
				_pfacing = 1 if d_center.x >= _px else -1
			_perform_dig(dtile.x, dtile.y, dt, _get_best_dig_power())
			return

	# 3. Dedicated ATTACK touch button (auto-aim at nearest visible zombie!)
	if _touch_controls.attack_held:
		var a_ang := _find_auto_aim_angle()
		_pfacing = 1 if cos(a_ang) >= 0.0 else -1
		_perform_attack(a_ang, true)
		return

	# 4. Desktop mouse controls
	var hover := _get_hover_tile()
	var htile: Vector2i = hover["tile"]

	if _mouse_down_r and hover["in_range"] and _world.is_diggable(htile.x, htile.y):
		_perform_dig(htile.x, htile.y, dt, _get_best_dig_power())
		return

	if not _mouse_down_l:
		return

	var wep: Dictionary = GameConfig.WEAPONS[_active_weapon]
	if wep["dig_power"] >= 1.0 and hover["in_range"] and _world.is_diggable(htile.x, htile.y):
		_perform_dig(htile.x, htile.y, dt, wep["dig_power"])
		return

	var aim_x := _mouse_world.x - _px
	var aim_y := _mouse_world.y - (_py + 0.45)
	_perform_attack(atan2(aim_y, aim_x), false)


func _perform_attack(angle: float, continuous_touch: bool) -> void:
	if _attack_timer > 0.0 or _reload_timer > 0.0:
		return

	var wep: Dictionary = GameConfig.WEAPONS[_active_weapon]
	if wep["category"] == "melee":
		_attack_timer = wep["cooldown"]
		_swing_anim = 0.16
		_visuals.spawn_slash(_px, _py + 0.48, angle, wep["color"])
		_sfx.play("melee")
		var hits := 0
		var max_hits: int = wep["cleave"]
		for i in range(_zombies.size() - 1, -1, -1):
			if hits >= max_hits:
				break
			var z: Dictionary = _zombies[i]
			var dx: float = z["x"] - _px
			var dy: float = (z["y"] + 0.4) - (_py + 0.45)
			if Vector2(dx, dy).length() <= wep["range"] + 0.45:
				var is_crit: bool = randf() < wep["crit_chance"]
				var dmg := int(round(float(wep["damage"]) * (wep["crit_mult"] if is_crit else 1.0)))
				var kb_dir := signf(dx) if absf(dx) > 0.01 else float(_pfacing)
				if _damage_zombie(i, dmg, kb_dir * wep["knockback"], is_crit):
					pass
				hits += 1
	else:
		if _magazines[_active_weapon] <= 0:
			if _p_ammo > 0:
				_start_reload()
			else:
				_attack_timer = 0.35
				_spawn_text(_px, _py + 1.05, "NO AMMO!", Color(0.99, 0.65, 0.65))
			return

		_magazines[_active_weapon] -= 1
		_attack_timer = wep["cooldown"]
		if not continuous_touch and not wep["automatic"]:
			_mouse_down_l = false

		var pellets: int = wep["pellets"]
		var spread: float = wep["spread"]
		var spd: float = wep["proj_speed"]
		_shake = 0.14 if _active_weapon == "shotgun" else 0.06
		_visuals.trigger_muzzle_flash(_px + cos(angle) * 0.45, _py + 0.48 + sin(angle) * 0.45, angle)
		_sfx.play("shotgun" if _active_weapon == "shotgun" else ("rifle" if _active_weapon == "rifle" else "pistol"))

		for _i in range(pellets):
			var a := angle + randf_range(-0.5, 0.5) * spread
			_spawn_projectile(
				_px + cos(a) * 0.38,
				_py + 0.48 + sin(a) * 0.38,
				cos(a) * spd,
				sin(a) * spd,
				wep["damage"],
				wep["knockback"],
				wep["range"] / spd,
				Color(1.0, 0.94, 0.54),
			)

		if _magazines[_active_weapon] == 0 and _p_ammo > 0:
			_start_reload()


func _perform_dig(tx: int, ty: int, dt: float, power: float) -> void:
	var hungry_fac := 0.72 if _p_hunger < 20.0 else 1.0
	var jim_boost := 1.0
	for c in _companions:
		if c["id"] == "jim" and c["rescued"] and not c["downed"]:
			if Vector2(c["x"] - _px, c["y"] - _py).length() < 4.5:
				jim_boost = 1.25
				break

	var dig_speed := 4.6 * power * hungry_fac * jim_boost * dt
	var res := _world.damage_tile(tx, ty, dig_speed)
	var t: int = res["tile"]
	var is_rock := t == TileType.ROCK or t == TileType.BUNKER_WALL
	_sfx.play("rock" if is_rock else "dig")

	var center := GameConfig.tile_to_world_center(tx, ty)
	if randf() < 0.28:
		var col := Color(0.42, 0.45, 0.50) if is_rock else (Color(0.60, 0.35, 0.26) if t == TileType.CLAY else Color(0.48, 0.31, 0.20))
		_visuals.spawn_dirt(center.x, center.y, col, 2)

	if res["broken"]:
		_sfx.play("break")
		_visuals.spawn_dirt(center.x, center.y, Color(0.52, 0.30, 0.15), 8)
		_visuals.refresh_all_tiles()
		if randf() < 0.045:
			_p_wood += 1
			_spawn_text(center.x, center.y + 0.4, "+1 Wood", Color(0.85, 0.47, 0.02))
	else:
		_visuals.refresh_all_tiles()


func _handle_interact() -> void:
	for c in _companions:
		if c["rescued"] and c["downed"] and Vector2(c["x"] - _px, c["y"] - _py).length() < 1.65:
			var use_med := _p_medkits > 0
			if use_med:
				_p_medkits -= 1
			c["downed"] = false
			c["downed_timer"] = 35.0
			c["hp"] = roundf(c["max_hp"] * (0.9 if use_med else 0.55))
			_sfx.play("rescue")
			_spawn_text(c["x"], c["y"] + 1.0, "%s REVIVED!" % c["profile"]["name"], Color(0.29, 0.87, 0.50), true)
			return

	for c in _companions:
		if not c["rescued"] and Vector2(c["x"] - _px, c["y"] - _py).length() < 1.85:
			c["rescued"] = true
			c["downed"] = false
			c["hp"] = c["max_hp"]
			c["hold_x"] = _px
			c["hold_y"] = _py
			for ch in _world.chambers:
				if ch["companion_id"] == c["id"]:
					ch["rescued"] = true
			_sfx.play("rescue")
			_spawn_text(c["x"], c["y"] + 1.15, "%s JOINED!" % c["profile"]["name"], Color(0.22, 0.74, 0.97), true)
			_add_toast('%s: "%s"' % [c["profile"]["name"], c["profile"]["rescue_line"]], Color(0.22, 0.74, 0.97))
			return

	for loot in _world.loot_spots:
		if loot["opened"] or loot["parachute_wy"] > -50.0:
			continue
		if Vector2(loot["wx"] - _px, loot["wy"] - _py).length() < 1.75:
			_open_loot(loot)
			return

	var ptx := int(floor(_px))
	if absf(_py) < 1.8:
		for dx in range(-1, 2):
			var tx := ptx + dx
			var t := _world.get_tile(tx, _world.surface_y)
			if t == TileType.HATCH_CLOSED:
				_world.set_tile(tx, _world.surface_y, TileType.HATCH_OPEN)
				_visuals.refresh_all_tiles()
				_sfx.play("break")
				return
			elif t == TileType.HATCH_OPEN:
				_world.set_tile(tx, _world.surface_y, TileType.HATCH_CLOSED)
				_visuals.refresh_all_tiles()
				_sfx.play("break")
				return
			elif t == TileType.TUNNEL and _p_wood > 0:
				_p_wood -= 1
				_world.set_tile(tx, _world.surface_y, TileType.HATCH_CLOSED)
				_visuals.refresh_all_tiles()
				_sfx.play("loot")
				_spawn_text(float(tx) + 0.5, 0.4, "Hatch Built!", Color(0.98, 0.75, 0.14))
				return


func _open_loot(loot: Dictionary) -> void:
	loot["opened"] = true
	_sfx.play("loot")
	if loot["kind"] == "buried_cache":
		var wep_id: String = loot["weapon"]
		var def: Dictionary = GameConfig.WEAPONS[wep_id]
		var is_new := not _unlocked_weapons.has(wep_id)
		_unlocked_weapons[wep_id] = true
		if is_new and def.has("mag_size"):
			_magazines[wep_id] = def["mag_size"]
		if is_new and def["tier"] > GameConfig.WEAPONS[_active_weapon]["tier"]:
			_active_weapon = wep_id
		var ammo_bonus := (30 if wep_id == "rifle" else (14 if wep_id == "shotgun" else 20)) if def["category"] == "ranged" else 10
		_p_ammo += ammo_bonus
		_p_wood += 1
		if is_new:
			_add_toast("Found %s! +%d Ammo" % [def["name"], ammo_bonus], Color(0.99, 0.88, 0.28))
			_spawn_text(loot["wx"], loot["wy"] + 0.9, "+%s!" % def["name"], Color(0.99, 0.88, 0.28), true)
		else:
			_add_toast("Spare %s cache (+%d Ammo)" % [def["name"], ammo_bonus], Color(0.98, 0.75, 0.14))
		for c in _companions:
			if c["rescued"] and GameConfig.WEAPONS[wep_id]["tier"] > GameConfig.WEAPONS[c["weapon"]]["tier"]:
				c["weapon"] = wep_id
				_factory.equip_weapon(c["rig"], wep_id)
				_add_toast("%s equipped %s!" % [c["profile"]["name"], def["name"]], Color(0.29, 0.87, 0.50))
				break
	elif loot["kind"] == "airdrop":
		_p_food += 2
		_p_medkits += 1
		_p_ammo += 24
		_p_wood += 2
		_add_toast("Airdrop looted! +2 Food, +1 Medkit, +24 Ammo, +2 Wood", Color(0.22, 0.74, 0.97))
		_spawn_text(loot["wx"], loot["wy"] + 0.85, "AIRDROP!", Color(0.22, 0.74, 0.97), true)
	else:
		_p_food += 1
		if randf() < 0.65:
			_p_medkits += 1
		var ammo_gain := randi_range(10, 19)
		_p_ammo += ammo_gain
		_p_wood += 1 + (1 if randf() < 0.5 else 0)
		_spawn_text(loot["wx"], loot["wy"] + 0.85, "+Food +%d Ammo" % ammo_gain, Color(0.98, 0.75, 0.14))


func _update_companions(dt: float) -> void:
	for c in _companions:
		var rig: Dictionary = c["rig"]
		if not c["rescued"]:
			var ct := GameConfig.world_to_tile(c["x"], c["y"] + 0.2)
			rig["root"].visible = _world.light[ct.y][ct.x] > 0
			_factory.animate_rig(rig, 1, 0.0, false, 0.0, false, false, false, false, dt)
			continue

		rig["root"].visible = true
		c["attack_timer"] = maxf(0.0, c["attack_timer"] - dt)
		c["swing_anim"] = maxf(0.0, c["swing_anim"] - dt)

		if c["downed"]:
			c["downed_timer"] -= dt
			if c["downed_timer"] <= 0.0:
				c["hp"] = roundf(c["max_hp"] * 0.25)
				c["downed"] = false
				c["downed_timer"] = 35.0
				_spawn_text(c["x"], c["y"] + 0.95, "%s recovered!" % c["profile"]["name"], Color(0.99, 0.90, 0.54))
			_factory.animate_rig(rig, c["facing"], 0.0, false, 0.0, true, false, false, false, dt)
			continue

		if c["id"] == "jim":
			c["medic_timer"] -= dt
			if c["medic_timer"] <= 0.0:
				c["medic_timer"] = 7.0
				if Vector2(_px - c["x"], _py - c["y"]).length() < 5.0 and _p_hp < _p_max_hp:
					_p_hp = minf(_p_max_hp, _p_hp + 5.0)
					_spawn_text(_px, _py + 1.0, "+5 HP (Jim)", Color(0.29, 0.87, 0.50))
				for ally in _companions:
					if ally["rescued"] and not ally["downed"] and ally["hp"] < ally["max_hp"]:
						if Vector2(ally["x"] - c["x"], ally["y"] - c["y"]).length() < 5.0:
							ally["hp"] = minf(ally["max_hp"], ally["hp"] + 5.0)

		var wep: Dictionary = GameConfig.WEAPONS[c["weapon"]]
		var aggro_range: float = maxf(wep["range"], 11.2) if wep["category"] == "ranged" else 7.2
		var nearest_idx := -1
		var nearest_dist := INF
		for zi in range(_zombies.size()):
			var z: Dictionary = _zombies[zi]
			var d := Vector2(z["x"] - c["x"], z["y"] - c["y"]).length()
			if d < aggro_range and d < nearest_dist and _has_los(c["x"], c["y"], z["x"], z["y"], wep["category"] == "ranged"):
				nearest_dist = d
				nearest_idx = zi

		var slot_off := -0.9 if c["id"] == "shane" else (0.9 if c["id"] == "dad" else -1.65)
		var target_x: float = (_px + slot_off) if _squad_order == "follow" else c["hold_x"]
		var target_y: float = _py if _squad_order == "follow" else c["hold_y"]
		if nearest_idx >= 0 and wep["category"] == "melee":
			target_x = _zombies[nearest_idx]["x"]
			target_y = _zombies[nearest_idx]["y"]

		if _squad_order == "follow" and Vector2(_px - c["x"], _py - c["y"]).length() > 18.0:
			c["x"] = _px + (0.5 if slot_off > 0 else -0.5)
			c["y"] = _py
			c["vx"] = 0.0
			c["vy"] = 0.0

		var dx := target_x - float(c["x"])
		var dy := target_y - float(c["y"])
		c["vx"] = signf(dx) * 4.8 if absf(dx) > 0.32 else 0.0

		var ct_body := GameConfig.world_to_tile(c["x"], c["y"] + 0.38)
		var in_tun := _world.is_climbable(ct_body.x, ct_body.y)
		if in_tun:
			c["vy"] = signf(dy) * 4.4 if absf(dy) > 0.25 else 0.0
		else:
			c["vy"] = maxf(-15.5, float(c["vy"]) - 25.6 * dt)
			if dy > 0.75 and absf(c["vy"]) < 0.2:
				c["vy"] = 9.0

		var res := _move_body(c["x"], c["y"], c["vx"], c["vy"], 0.28, 0.85, dt, true)
		c["x"] = res["x"]
		c["y"] = res["y"]
		c["vx"] = res["vx"]
		c["vy"] = res["vy"]

		if nearest_idx >= 0:
			c["facing"] = 1 if _zombies[nearest_idx]["x"] >= c["x"] else -1
		elif absf(c["vx"]) > 0.2:
			c["facing"] = 1 if c["vx"] > 0.0 else -1

		var is_mov := absf(c["vx"]) > 0.25 or (in_tun and absf(c["vy"]) > 0.25)
		if is_mov:
			c["walk_anim"] += dt * 9.0

		if nearest_idx >= 0 and c["attack_timer"] <= 0.0:
			var tz: Dictionary = _zombies[nearest_idx]
			var aim_x: float = tz["x"] - c["x"]
			var aim_y: float = (tz["y"] + 0.42) - (c["y"] + 0.42)
			var dist := Vector2(aim_x, aim_y).length()
			if wep["category"] == "melee" and dist <= wep["range"] + 0.45:
				var dmg := int(round(float(wep["damage"]) * float(c["profile"]["melee_mult"])))
				var ang := atan2(aim_y, aim_x)
				c["attack_timer"] = wep["cooldown"] * (0.85 if c["id"] == "shane" else 1.0)
				c["swing_anim"] = 0.16
				_visuals.spawn_slash(c["x"], c["y"] + 0.45, ang, wep["color"])
				_sfx.play("melee")
				var hits := 0
				for zi in range(_zombies.size() - 1, -1, -1):
					if hits >= wep["cleave"]:
						break
					var z2: Dictionary = _zombies[zi]
					if Vector2(z2["x"] - c["x"], z2["y"] - c["y"]).length() <= wep["range"] + 0.5:
						var kd := signf(z2["x"] - c["x"]) if absf(z2["x"] - c["x"]) > 0.01 else float(c["facing"])
						_damage_zombie(zi, dmg, kd * wep["knockback"], false)
						hits += 1
			elif wep["category"] == "ranged" and dist <= wep["range"]:
				var ang := atan2(aim_y, aim_x)
				var pellets: int = wep["pellets"]
				var spread: float = wep["spread"]
				var spd: float = wep["proj_speed"]
				var dmg := int(round(float(wep["damage"]) * float(c["profile"]["ranged_mult"])))
				c["attack_timer"] = wep["cooldown"] * 1.15
				_visuals.trigger_muzzle_flash(c["x"] + cos(ang) * 0.45, c["y"] + 0.45 + sin(ang) * 0.45, ang)
				_sfx.play("shotgun" if wep["id"] == "shotgun" else ("rifle" if wep["id"] == "rifle" else "pistol"))
				for _i in range(pellets):
					var a := ang + randf_range(-0.5, 0.5) * spread
					_spawn_projectile(
						c["x"] + cos(a) * 0.38,
						c["y"] + 0.45 + sin(a) * 0.38,
						cos(a) * spd,
						sin(a) * spd,
						dmg,
						wep["knockback"],
						wep["range"] / spd,
						Color(0.58, 0.77, 0.99),
					)

		rig["root"].position = Vector3(c["x"], c["y"], 0.22)
		_factory.equip_weapon(rig, c["weapon"])
		_factory.animate_rig(rig, c["facing"], c["walk_anim"], is_mov, c["swing_anim"], false, false, false, false, dt)


func _has_los(x0: float, y0: float, x1: float, y1: float, check_walls: bool) -> bool:
	if not check_walls:
		return absf(y1 - y0) < 1.35
	var steps := maxi(2, int(Vector2(x1 - x0, y1 - y0).length() / 0.7))
	for i in range(1, steps):
		var t := float(i) / float(steps)
		var sx := lerpf(x0, x1, t)
		var sy := lerpf(y0 + 0.45, y1 + 0.45, t)
		var tile := GameConfig.world_to_tile(sx, sy)
		if _world.is_solid_for_zombie(tile.x, tile.y):
			return false
	return true


func _update_zombie_spawns(dt: float) -> void:
	var is_night := _day_time >= 0.65
	var cap := mini(34, (12 if is_night else 6) + _day * 3 + (10 if _extraction_active else 0))
	if _zombies.size() >= cap:
		return
	_spawn_timer -= dt
	if _spawn_timer > 0.0:
		return
	_spawn_timer = 1.5 if _extraction_active else (maxf(1.3, 3.6 - float(_day) * 0.25) if is_night else maxf(3.2, 6.2 - float(_day) * 0.3))
	var side := -1.0 if randf() < 0.5 else 1.0
	var sx := clampf(_px + side * 12.5, 2.0, float(_world.width - 2))
	var ztype := "walker"
	var roll := randf()
	if _day >= 4 and roll < 0.18:
		ztype = "brute"
	elif (is_night and _day >= 3) or (_day >= 5 and roll < 0.42):
		ztype = "crawler"
	elif (is_night or _day >= 2) and roll < 0.60:
		ztype = "runner"
	_spawn_zombie(ztype, sx, 0.0)


func _spawn_zombie(ztype: String, wx: float, wy: float) -> void:
	var mult := 1.0 + float(_day - 1) * 0.1
	var half_w := 0.28
	var height := 0.88
	var max_hp := 46.0 * mult
	var speed := 2.15
	var dmg := 10.0 * mult
	var model_path := "res://assets/models/zombie_walker.glb"
	match ztype:
		"runner":
			half_w = 0.25
			height = 0.82
			max_hp = 35.0 * mult
			speed = 4.1
			dmg = 12.0 * mult
			model_path = "res://assets/models/zombie_runner.glb"
		"brute":
			half_w = 0.38
			height = 1.02
			max_hp = 130.0 * mult
			speed = 1.7
			dmg = 22.0 * mult
			model_path = "res://assets/models/zombie_brute.glb"
		"crawler":
			half_w = 0.28
			height = 0.60
			max_hp = 40.0 * mult
			speed = 3.05
			dmg = 11.0 * mult
			model_path = "res://assets/models/zombie_crawler.glb"

	var rig := _factory.spawn_character_rig(model_path, "", Color(0.18, 0.03, 0.04, 1.0), 0.020)
	rig["root"].position = Vector3(wx, wy, 0.22)
	_entity_root.add_child(rig["root"])
	_zombies.append({
		"type": ztype,
		"rig": rig,
		"x": wx,
		"y": wy,
		"vx": 0.0,
		"vy": 0.0,
		"half_w": half_w,
		"height": height,
		"hp": roundf(max_hp),
		"max_hp": roundf(max_hp),
		"speed": speed,
		"damage": roundf(dmg),
		"facing": -1,
		"attack_cd": 0.0,
		"hit_flash": 0.0,
		"walk_anim": randf() * 6.0,
		"patrol_dir": -1.0 if randf() < 0.5 else 1.0,
		"patrol_timer": randf_range(2.0, 5.0),
	})


func _update_zombies(dt: float) -> void:
	var is_night := _day_time >= 0.65
	for z in _zombies:
		z["attack_cd"] = maxf(0.0, z["attack_cd"] - dt)
		z["hit_flash"] = maxf(0.0, z["hit_flash"] - dt)

		var target_pos := Vector2.ZERO
		var has_target := false
		var best_d := INF
		var max_det := 18.0 if is_night else 10.6

		# Consider Jayce
		if z["type"] == "crawler":
			var d := Vector2(_px - z["x"], _py - z["y"]).length()
			if d < 16.5:
				best_d = d
				target_pos = Vector2(_px, _py)
				has_target = true
		elif (_py >= -0.35 or absf(_py - z["y"]) < 1.3) and Vector2(_px - z["x"], _py - z["y"]).length() < max_det:
			best_d = Vector2(_px - z["x"], _py - z["y"]).length()
			target_pos = Vector2(_px, _py)
			has_target = true

		# Consider Companions
		for c in _companions:
			if not c["rescued"] or c["downed"]:
				continue
			var d2 := Vector2(c["x"] - z["x"], c["y"] - z["y"]).length()
			if z["type"] == "crawler":
				if d2 < 16.5 and d2 < best_d:
					best_d = d2
					target_pos = Vector2(c["x"], c["y"])
					has_target = true
			elif (c["y"] >= -0.35 or absf(c["y"] - z["y"]) < 1.3) and d2 < max_det and d2 < best_d:
				best_d = d2
				target_pos = Vector2(c["x"], c["y"])
				has_target = true

		var desired_vx := 0.0
		if has_target:
			var dx := target_pos.x - float(z["x"])
			if absf(dx) > 0.2:
				desired_vx = signf(dx) * float(z["speed"]) * (1.12 if is_night else 1.0)
				z["facing"] = int(signf(dx))
		else:
			z["patrol_timer"] -= dt
			if z["patrol_timer"] <= 0.0:
				z["patrol_timer"] = randf_range(2.0, 5.0)
				z["patrol_dir"] *= -1.0
			desired_vx = float(z["patrol_dir"]) * float(z["speed"]) * 0.45
			z["facing"] = int(z["patrol_dir"])

		if absf(z["vx"]) > float(z["speed"]) * 1.25:
			z["vx"] *= pow(0.08, dt)
		else:
			z["vx"] = desired_vx

		var z_tile := GameConfig.world_to_tile(z["x"], z["y"] + 0.18)
		if z["type"] == "crawler" and _world.get_tile(z_tile.x, z_tile.y) == TileType.TUNNEL and has_target:
			var dy := target_pos.y - float(z["y"])
			z["vy"] = signf(dy) * 2.75 if absf(dy) > 0.3 else 0.0
		else:
			z["vy"] = maxf(-15.5, float(z["vy"]) - 25.6 * dt)

		var res := _move_body(z["x"], z["y"], z["vx"], z["vy"], z["half_w"], z["height"], dt, false)
		# Check hatch chewing if blocked horizontally
		if absf(desired_vx) > 0.1 and res["vx"] == 0.0:
			var probe_tx := int(floor(float(z["x"]) + signf(desired_vx) * (float(z["half_w"]) + 0.12)))
			_zombie_chew_hatch(z, probe_tx, _world.surface_y, dt)
		# Check hatch chewing underfoot at night
		if is_night and _py < float(z["y"]) - 0.5 and absf(_px - float(z["x"])) < 3.8:
			var foot_t := GameConfig.world_to_tile(z["x"], float(z["y"]) - 0.05)
			_zombie_chew_hatch(z, foot_t.x, foot_t.y, dt)

		z["x"] = res["x"]
		z["y"] = res["y"]
		z["vx"] = res["vx"]
		z["vy"] = res["vy"]
		if absf(z["vx"]) > 0.2:
			z["walk_anim"] += dt * 8.0

		if z["attack_cd"] <= 0.0:
			if absf(_px - z["x"]) < float(z["half_w"]) + 0.44 and absf(_py - z["y"]) < 0.88 and _invuln_timer <= 0.0:
				_p_hp = maxf(0.0, _p_hp - float(z["damage"]))
				_invuln_timer = 0.55
				z["attack_cd"] = 0.95
				_visuals.spawn_blood(_px, _py + 0.45, 5)
				_spawn_text(_px, _py + 1.0, "-%d" % int(z["damage"]), Color(0.94, 0.27, 0.27), true)
			else:
				for c in _companions:
					if not c["rescued"] or c["downed"]:
						continue
					if absf(c["x"] - z["x"]) < float(z["half_w"]) + 0.44 and absf(c["y"] - z["y"]) < 0.88:
						c["hp"] -= float(z["damage"])
						_visuals.spawn_blood(c["x"], c["y"] + 0.45, 4)
						if c["hp"] <= 0.0:
							c["hp"] = 0.0
							c["downed"] = true
							c["downed_timer"] = 35.0
							_spawn_text(c["x"], c["y"] + 1.05, "%s DOWN! [E] Revive" % c["profile"]["name"], Color(0.99, 0.65, 0.65), true)
						z["attack_cd"] = 1.0
						break

		var zt := GameConfig.world_to_tile(z["x"], z["y"] + 0.25)
		z["rig"]["root"].visible = (zt.y <= _world.surface_y) or (_world.light[zt.y][zt.x] == 2)
		z["rig"]["root"].position = Vector3(z["x"], z["y"], 0.22)
		_factory.animate_rig(z["rig"], z["facing"], z["walk_anim"], absf(z["vx"]) > 0.2, 0.0, false, true, z["type"] == "crawler", z["hit_flash"] > 0.0, dt)


func _zombie_chew_hatch(z: Dictionary, tx: int, ty: int, dt: float) -> void:
	if _world.get_tile(tx, ty) != TileType.HATCH_CLOSED:
		return
	var mult := 2.5 if z["type"] == "brute" else 1.0
	if randf() < 0.08:
		_visuals.spawn_dirt(float(tx) + 0.5, 0.0, Color(0.57, 0.25, 0.05), 2)
	if _world.damage_hatch(tx, ty, float(z["damage"]) * mult * dt * 0.75):
		_visuals.spawn_dirt(float(tx) + 0.5, 0.0, Color(0.47, 0.20, 0.06), 12)
		_spawn_text(float(tx) + 0.5, 0.45, "HATCH BREACHED!", Color(0.97, 0.44, 0.44), true)
		_sfx.play("break")
		_visuals.refresh_all_tiles()


func _damage_zombie(idx: int, dmg: int, kb_x: float, is_crit: bool) -> bool:
	var z: Dictionary = _zombies[idx]
	z["hp"] -= float(dmg)
	z["hit_flash"] = 0.14
	z["vx"] = kb_x * (0.35 if z["type"] == "brute" else 0.85)
	_visuals.spawn_blood(z["x"], z["y"] + float(z["height"]) * 0.5, 6)
	_spawn_text(
		z["x"],
		z["y"] + float(z["height"]) + 0.18,
		("%d!" % dmg) if is_crit else ("%d" % dmg),
		Color(0.99, 0.88, 0.28) if is_crit else Color(0.97, 0.44, 0.44),
		is_crit,
	)
	_sfx.play("hit")
	if z["hp"] <= 0.0:
		z["rig"]["root"].queue_free()
		_zombies.remove_at(idx)
		_kills += 1
		return true
	return false


func _spawn_projectile(x: float, y: float, vx: float, vy: float, dmg: int, kb: float, life: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.6
	mi.mesh = _proj_mesh
	mi.material_override = mat
	mi.position = Vector3(x, y, 0.0)
	_proj_root.add_child(mi)
	_projectiles.append({"node": mi, "x": x, "y": y, "vx": vx, "vy": vy, "damage": dmg, "knockback": kb, "life": life})


func _update_projectiles(dt: float) -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _projectiles[i]
		p["life"] -= dt
		p["x"] += p["vx"] * dt
		p["y"] += p["vy"] * dt
		if p["life"] <= 0.0:
			p["node"].queue_free()
			_projectiles.remove_at(i)
			continue
		var tile := GameConfig.world_to_tile(p["x"], p["y"])
		if _world.is_solid_for_zombie(tile.x, tile.y):
			_visuals.spawn_dirt(p["x"], p["y"], Color(0.6, 0.63, 0.68), 3)
			p["node"].queue_free()
			_projectiles.remove_at(i)
			continue
		p["node"].position = Vector3(p["x"], p["y"], 0.0)
		var hit := false
		for zi in range(_zombies.size() - 1, -1, -1):
			var z: Dictionary = _zombies[zi]
			if absf(p["x"] - z["x"]) < float(z["half_w"]) * 1.2 and p["y"] >= z["y"] and p["y"] <= z["y"] + z["height"]:
				_damage_zombie(zi, p["damage"], signf(p["vx"]) * float(p["knockback"]), false)
				hit = true
				break
		if hit:
			p["node"].queue_free()
			_projectiles.remove_at(i)


func _update_lighting() -> void:
	var sources: Array[Dictionary] = [{"wx": _px, "wy": _py + 0.4, "r": 6.2}]
	for c in _companions:
		if c["rescued"] and not c["downed"]:
			sources.append({"wx": c["x"], "wy": c["y"] + 0.4, "r": 4.5})
	_world.update_lighting(sources)
	_visuals.refresh_fog()


func _get_best_dig_power() -> float:
	var best := 1.0
	for wid in _unlocked_weapons.keys():
		best = maxf(best, GameConfig.WEAPONS[wid]["dig_power"])
	return best


func _select_slot(idx: int) -> void:
	if idx < 0 or idx >= GameConfig.WEAPON_ORDER.size():
		return
	var wid: String = GameConfig.WEAPON_ORDER[idx]
	if not _unlocked_weapons.has(wid):
		return
	if _active_weapon != wid:
		_active_weapon = wid
		_reload_timer = 0.0
		_reloading_weapon = ""
	_refresh_hud(true)


func _cycle_weapon(dir: int) -> void:
	var owned: Array[String] = []
	for wid in GameConfig.WEAPON_ORDER:
		if _unlocked_weapons.has(wid):
			owned.append(wid)
	if owned.size() <= 1:
		return
	var idx := owned.find(_active_weapon)
	_active_weapon = owned[(idx + dir + owned.size()) % owned.size()]
	_reload_timer = 0.0
	_reloading_weapon = ""
	_refresh_hud(true)


func _start_reload() -> void:
	var def: Dictionary = GameConfig.WEAPONS[_active_weapon]
	if def["category"] != "ranged" or _reload_timer > 0.0 or _p_ammo <= 0:
		return
	if _magazines[_active_weapon] >= def["mag_size"]:
		return
	_reloading_weapon = _active_weapon
	_reload_timer = def["reload_time"]


func _use_medkit() -> bool:
	if _p_medkits <= 0 or _p_hp >= _p_max_hp:
		return false
	_p_medkits -= 1
	_p_hp = minf(_p_max_hp, _p_hp + 48.0)
	return true


func _use_food() -> bool:
	if _p_food <= 0 or (_p_hunger >= _p_max_hunger and _p_hp >= _p_max_hp):
		return false
	_p_food -= 1
	_p_hunger = minf(_p_max_hunger, _p_hunger + 48.0)
	_p_hp = minf(_p_max_hp, _p_hp + 12.0)
	return true


func _trigger_food() -> void:
	if _use_food():
		_sfx.play("loot")
		_spawn_text(_px, _py + 1.05, "+48 Food", Color(0.98, 0.75, 0.14))
		_refresh_hud(true)


func _trigger_medkit() -> void:
	if _use_medkit():
		_sfx.play("loot")
		_spawn_text(_px, _py + 1.05, "+48 HP", Color(0.29, 0.87, 0.50))
		_refresh_hud(true)


func _toggle_squad_order() -> void:
	_squad_order = "hold" if _squad_order == "follow" else "follow"
	for c in _companions:
		if c["rescued"]:
			c["hold_x"] = c["x"]
			c["hold_y"] = c["y"]
	_add_toast(
		"Squad: FOLLOW JAYCE!" if _squad_order == "follow" else "Squad: HOLD POSITION!",
		Color(0.22, 0.74, 0.97),
	)
	_refresh_hud(true)


func _detect_touch_device() -> bool:
	if DisplayServer.is_touchscreen_available():
		return true
	if OS.has_feature("web"):
		var res = JavaScriptBridge.eval("(navigator.maxTouchPoints > 0) || ('ontouchstart' in window)")
		return bool(res)
	return false


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	var origin := _camera.project_ray_origin(screen_pos)
	var dir := _camera.project_ray_normal(screen_pos)
	var hit = Plane(Vector3.BACK, 0.0).intersects_ray(origin, dir)
	if hit != null:
		var v := hit as Vector3
		return Vector2(v.x, v.y)
	return Vector2(_px + float(_pfacing), _py + 0.45)


func _pick_directional_dig_tile() -> Vector2i:
	var dir := _touch_controls.move_vec
	if dir.length() < 0.22:
		dir = _touch_controls.last_dir
	if dir.length() < 0.22:
		dir = Vector2(float(_pfacing), 0.0)
	dir = dir.normalized()

	var origin := Vector2(_px, _py + 0.45)
	for dist in [0.75, 1.25, 1.75]:
		var probe: Vector2 = origin + dir * float(dist)
		var tile := GameConfig.world_to_tile(probe.x, probe.y)
		if _world.is_diggable(tile.x, tile.y):
			return tile

	if dir.y < -0.55:
		var below := GameConfig.world_to_tile(_px, _py - 0.15)
		if _world.is_diggable(below.x, below.y):
			return below
	elif dir.y > 0.55:
		var above := GameConfig.world_to_tile(_px, _py + 1.05)
		if _world.is_diggable(above.x, above.y):
			return above
	else:
		var sx := 1.0 if dir.x >= 0.0 else -1.0
		var ahead_mid := GameConfig.world_to_tile(_px + sx * 0.85, _py + 0.45)
		if _world.is_diggable(ahead_mid.x, ahead_mid.y):
			return ahead_mid
		var ahead_low := GameConfig.world_to_tile(_px + sx * 0.85, _py + 0.15)
		if _world.is_diggable(ahead_low.x, ahead_low.y):
			return ahead_low
	return Vector2i(-1, -1)


func _find_auto_aim_angle() -> float:
	var wep: Dictionary = GameConfig.WEAPONS[_active_weapon]
	var max_r: float = float(wep["range"]) + (1.2 if wep["category"] == "melee" else 0.0)
	var best_idx := -1
	var best_d := INF
	for i in range(_zombies.size()):
		var z: Dictionary = _zombies[i]
		var d := Vector2(float(z["x"]) - _px, (float(z["y"]) + 0.4) - (_py + 0.45)).length()
		if d <= max_r and d < best_d and _has_los(_px, _py, z["x"], z["y"], wep["category"] == "ranged"):
			best_d = d
			best_idx = i
	if best_idx >= 0:
		var tz: Dictionary = _zombies[best_idx]
		return atan2((float(tz["y"]) + 0.42) - (_py + 0.45), float(tz["x"]) - _px)
	var aim := _touch_controls.last_dir
	if aim.length() < 0.2:
		return 0.0 if _pfacing >= 0 else PI
	return atan2(aim.y, aim.x)


func _short_interact_label(prompt: String) -> String:
	if prompt == "":
		return ""
	if prompt.contains("Revive"):
		return "REVIVE"
	if prompt.contains("Rescue"):
		return "RESCUE"
	if prompt.contains("Weapon Cache"):
		return "CHEST"
	if prompt.contains("Loot"):
		return "LOOT"
	if prompt.contains("Open Surface"):
		return "OPEN"
	if prompt.contains("Close Surface"):
		return "CLOSE"
	if prompt.contains("Build Tunnel"):
		return "HATCH"
	return "USE"


func _sync_touch_exclusions() -> void:
	if _touch_controls == null:
		return
	var rects: Array[Rect2] = []
	for ctrl in [_vitals_panel, _center_panel, _right_vbox, _hotbar_panel, _btn_prompt]:
		if ctrl != null and ctrl.visible:
			rects.append(ctrl.get_global_rect())
	_touch_controls.ui_exclusion_rects = rects


func _update_mouse_world() -> void:
	_mouse_world = _screen_to_world(get_viewport().get_mouse_position())


func _get_hover_tile() -> Dictionary:
	var tile := GameConfig.world_to_tile(_mouse_world.x, _mouse_world.y)
	var center := GameConfig.tile_to_world_center(tile.x, tile.y)
	var dist := Vector2(center.x - _px, center.y - (_py + 0.45)).length()
	return {"tile": tile, "in_range": dist <= 2.65}


func _clamp_camera() -> void:
	_camera.position.x = clampf(_camera.position.x, 9.0, float(_world.width) - 9.0)
	_camera.position.y = clampf(_camera.position.y, float(_world.surface_y - _world.height) + 5.5, 4.5)


func _add_toast(text: String, color: Color = Color.WHITE) -> void:
	_toasts.append({"text": text, "ttl": 4.0, "color": color})
	if _toasts.size() > 4:
		_toasts.remove_at(0)


func _spawn_text(wx: float, wy: float, text: String, color: Color, bold: bool = false) -> void:
	_floating_texts.append({"wx": wx, "wy": wy, "text": text, "color": color, "life": 0.95, "max": 0.95, "bold": bold})


func _get_interact_prompt() -> String:
	for c in _companions:
		if c["rescued"] and c["downed"] and Vector2(c["x"] - _px, c["y"] - _py).length() < 1.65:
			return "[E] Revive %s" % c["profile"]["name"]
		if not c["rescued"] and Vector2(c["x"] - _px, c["y"] - _py).length() < 1.85:
			return "[E] Rescue %s (%s)" % [c["profile"]["name"], c["profile"]["role"]]
	for loot in _world.loot_spots:
		if not loot["opened"] and loot["parachute_wy"] < -50.0 and Vector2(loot["wx"] - _px, loot["wy"] - _py).length() < 1.75:
			return "[E] Open Weapon Cache" if loot["kind"] == "buried_cache" else "[E] Loot Supply Crate"
	var ptx := int(floor(_px))
	if absf(_py) < 1.8:
		for dx in range(-1, 2):
			var t := _world.get_tile(ptx + dx, _world.surface_y)
			if t == TileType.HATCH_CLOSED:
				return "[E] Open Surface Hatch"
			if t == TileType.HATCH_OPEN:
				return "[E] Close Surface Hatch"
			if t == TileType.TUNNEL and _p_wood > 0:
				return "[E] Build Tunnel Hatch (1 Wood)"
	return ""


func _handle_victory() -> void:
	_sfx.play("rescue")
	_save_data["extracted_count"] += 1
	_update_best_save()
	_set_phase(Phase.VICTORY)


func _handle_gameover() -> void:
	_sfx.play("alert")
	_update_best_save()
	_set_phase(Phase.GAMEOVER)


func _update_best_save() -> void:
	_save_data["best_days"] = maxi(_save_data["best_days"], _day)
	_save_data["best_kills"] = maxi(_save_data["best_kills"], _kills)
	_save_data["best_depth"] = maxi(_save_data["best_depth"], _max_depth_m)
	var f := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_save_data))
		f.close()


func _load_save() -> void:
	if not FileAccess.file_exists(GameConfig.SAVE_PATH):
		return
	var f := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary:
			_save_data["best_days"] = int(parsed.get("best_days", 0))
			_save_data["best_kills"] = int(parsed.get("best_kills", 0))
			_save_data["best_depth"] = int(parsed.get("best_depth", 0))
			_save_data["extracted_count"] = int(parsed.get("extracted_count", 0))


# ---------------------------------------------------------------------------
# UI & SCREEN OVERLAYS
# ---------------------------------------------------------------------------

func _make_panel_style(bg := Color(0.06, 0.08, 0.12, 0.86), border := Color(1, 1, 1, 0.16), radius := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	return sb


func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	add_child(_ui_layer)

	_screen_draw = Control.new()
	_screen_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_draw.draw.connect(_on_screen_draw)
	_ui_layer.add_child(_screen_draw)

	_hud_container = Control.new()
	_hud_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_hud_container)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_hud_container.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root_vbox)

	# TOP BAR
	var top_hbox := HBoxContainer.new()
	top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(top_hbox)

	# Left Vitals Card
	_vitals_panel = PanelContainer.new()
	_vitals_panel.custom_minimum_size = Vector2(248, 0)
	_vitals_panel.add_theme_stylebox_override("panel", _make_panel_style())
	top_hbox.add_child(_vitals_panel)

	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 5)
	_vitals_panel.add_child(vv)

	_lbl_player_title = Label.new()
	_lbl_player_title.add_theme_font_size_override("font_size", 13)
	vv.add_child(_lbl_player_title)

	_lbl_hp = Label.new()
	_lbl_hp.add_theme_font_size_override("font_size", 11)
	vv.add_child(_lbl_hp)
	_bar_hp = _make_bar(Color(0.14, 0.78, 0.36))
	vv.add_child(_bar_hp)

	_lbl_hunger = Label.new()
	_lbl_hunger.add_theme_font_size_override("font_size", 11)
	vv.add_child(_lbl_hunger)
	_bar_hunger = _make_bar(Color(0.96, 0.62, 0.05))
	vv.add_child(_bar_hunger)

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 6)
	vv.add_child(res_row)

	_btn_food = Button.new()
	_btn_food.text = "Food 1"
	_btn_food.custom_minimum_size = Vector2(74, 28)
	_btn_food.pressed.connect(_trigger_food)
	res_row.add_child(_btn_food)

	_btn_med = Button.new()
	_btn_med.text = "Med 1"
	_btn_med.custom_minimum_size = Vector2(70, 28)
	_btn_med.pressed.connect(_trigger_medkit)
	res_row.add_child(_btn_med)

	_lbl_resources = Label.new()
	_lbl_resources.add_theme_font_size_override("font_size", 11)
	_lbl_resources.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))
	vv.add_child(_lbl_resources)

	var sp1 := Control.new()
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hbox.add_child(sp1)

	# Center Day Card
	_center_panel = PanelContainer.new()
	_center_panel.custom_minimum_size = Vector2(236, 0)
	_center_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_center_panel.add_theme_stylebox_override("panel", _make_panel_style())
	top_hbox.add_child(_center_panel)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	_center_panel.add_child(cv)

	_lbl_day = Label.new()
	_lbl_day.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_day.add_theme_font_size_override("font_size", 16)
	cv.add_child(_lbl_day)

	_lbl_phase = Label.new()
	_lbl_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_phase.add_theme_font_size_override("font_size", 12)
	cv.add_child(_lbl_phase)

	_bar_day = _make_bar(Color(0.96, 0.56, 0.12))
	_bar_day.max_value = 1.0
	cv.add_child(_bar_day)

	_lbl_extract = Label.new()
	_lbl_extract.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_extract.add_theme_font_size_override("font_size", 12)
	_lbl_extract.add_theme_color_override("font_color", Color(0.35, 0.96, 0.55))
	_lbl_extract.visible = false
	cv.add_child(_lbl_extract)

	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hbox.add_child(sp2)

	# Right Squad + Mini Buttons
	_right_vbox = VBoxContainer.new()
	_right_vbox.add_theme_constant_override("separation", 6)
	top_hbox.add_child(_right_vbox)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 6)
	_right_vbox.add_child(btn_row)

	_btn_touch = Button.new()
	_btn_touch.text = "Touch"
	_btn_touch.pressed.connect(func():
		_touch_controls.enabled = not _touch_controls.enabled
		if not _touch_controls.enabled:
			_touch_controls.reset_touches()
		_refresh_hud(true)
	)
	btn_row.add_child(_btn_touch)

	_btn_mute = Button.new()
	_btn_mute.text = "SFX"
	_btn_mute.pressed.connect(func(): _sfx.toggle_mute(); _refresh_hud(true))
	btn_row.add_child(_btn_mute)

	var btn_pause := Button.new()
	btn_pause.text = "Pause"
	btn_pause.pressed.connect(func():
		if _phase == Phase.PLAYING: _set_phase(Phase.PAUSED)
		elif _phase == Phase.PAUSED: _set_phase(Phase.PLAYING)
	)
	btn_row.add_child(btn_pause)

	var squad_panel := PanelContainer.new()
	squad_panel.custom_minimum_size = Vector2(248, 0)
	squad_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_right_vbox.add_child(squad_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 5)
	squad_panel.add_child(sv)

	var sh := HBoxContainer.new()
	sv.add_child(sh)
	var sq_lbl := Label.new()
	sq_lbl.text = "FAMILY SQUAD"
	sq_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sq_lbl.add_theme_font_size_override("font_size", 12)
	sh.add_child(sq_lbl)

	_lbl_power = Label.new()
	_lbl_power.add_theme_font_size_override("font_size", 12)
	_lbl_power.add_theme_color_override("font_color", Color(0.99, 0.82, 0.30))
	sh.add_child(_lbl_power)

	_btn_order = Button.new()
	_btn_order.text = "Squad: FOLLOW"
	_btn_order.custom_minimum_size = Vector2(0, 28)
	_btn_order.pressed.connect(_toggle_squad_order)
	sv.add_child(_btn_order)

	for _i in range(3):
		var row_v := VBoxContainer.new()
		row_v.add_theme_constant_override("separation", 2)
		var row_lbl := Label.new()
		row_lbl.add_theme_font_size_override("font_size", 11)
		var row_bar := _make_bar(Color(0.14, 0.78, 0.36))
		row_bar.custom_minimum_size = Vector2(0, 6)
		row_v.add_child(row_lbl)
		row_v.add_child(row_bar)
		sv.add_child(row_v)
		_squad_rows.append({"label": row_lbl, "bar": row_bar})

	var mid_sp := Control.new()
	mid_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(mid_sp)

	# BOTTOM BAR
	var bot_v := VBoxContainer.new()
	bot_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_v.add_theme_constant_override("separation", 6)
	root_vbox.add_child(bot_v)

	_lbl_toasts = Label.new()
	_lbl_toasts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_toasts.add_theme_font_size_override("font_size", 14)
	_lbl_toasts.add_theme_color_override("font_color", Color(0.99, 0.92, 0.65))
	bot_v.add_child(_lbl_toasts)

	var prompt_center := CenterContainer.new()
	prompt_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_v.add_child(prompt_center)

	_btn_prompt = Button.new()
	_btn_prompt.custom_minimum_size = Vector2(210, 34)
	_btn_prompt.add_theme_font_size_override("font_size", 14)
	_btn_prompt.add_theme_color_override("font_color", Color(0.99, 0.86, 0.36))
	_btn_prompt.pressed.connect(_handle_interact)
	prompt_center.add_child(_btn_prompt)

	var hotbar_center := CenterContainer.new()
	hotbar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_v.add_child(hotbar_center)

	_hotbar_panel = PanelContainer.new()
	_hotbar_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.12, 0.86), Color(1, 1, 1, 0.16), 10))
	hotbar_center.add_child(_hotbar_panel)

	var hb_row := HBoxContainer.new()
	hb_row.add_theme_constant_override("separation", 5)
	_hotbar_panel.add_child(hb_row)

	for i in range(GameConfig.WEAPON_ORDER.size()):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(74, 52)
		var slot_idx := i
		btn.pressed.connect(func(): _select_slot(slot_idx))
		hb_row.add_child(btn)
		_slot_buttons.append({"btn": btn})

	_lbl_hint = Label.new()
	_lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_hint.add_theme_font_size_override("font_size", 11)
	_lbl_hint.add_theme_color_override("font_color", Color(0.75, 0.78, 0.84))
	_lbl_hint.text = "[A/D] Move · [W/S] Climb/Jump · [LMB] Attack/Dig · [RMB] Quick-Dig · [E] Loot/Hatch/Rescue · [F] Squad · [R] Reload"
	bot_v.add_child(_lbl_hint)

	# Multi-touch iPad Controls Layer (auto-enabled on touch devices, toggleable via HUD button)
	_touch_controls = TouchControls.new()
	_touch_controls.enabled = _detect_touch_device()
	_touch_controls.interact_pressed.connect(_handle_interact)
	_touch_controls.reload_pressed.connect(_start_reload)
	_ui_layer.add_child(_touch_controls)
	_ui_layer.move_child(_touch_controls, _hud_container.get_index())

	# Modal Backdrop
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.color = Color(0.02, 0.03, 0.06, 0.78)
	_ui_layer.add_child(_modal_backdrop)

	var modal_center := CenterContainer.new()
	modal_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.add_child(modal_center)

	_modal_box = PanelContainer.new()
	_modal_box.custom_minimum_size = Vector2(580, 0)
	_modal_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.12, 0.96), Color(1, 1, 1, 0.2), 14))
	modal_center.add_child(_modal_box)


func _make_bar(fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.1)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_color
	fg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func _set_phase(p: Phase) -> void:
	_phase = p
	_mouse_down_l = false
	_mouse_down_r = false
	_touch_hover_valid = false
	if _touch_controls != null:
		_touch_controls.reset_touches()
		_touch_controls.visible = (p == Phase.PLAYING)
	_hud_container.visible = (p == Phase.PLAYING)
	_modal_backdrop.visible = (p != Phase.PLAYING)
	_rebuild_modal()
	_refresh_hud(true)


func _rebuild_modal() -> void:
	for ch in _modal_box.get_children():
		ch.queue_free()
	if _phase == Phase.PLAYING:
		return

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_modal_box.add_child(v)

	var title := Label.new()
	title.add_theme_font_size_override("font_size", 30)
	v.add_child(title)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 14)
	v.add_child(body)

	var rescued := 0
	for c in _companions:
		if c["rescued"]:
			rescued += 1

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	v.add_child(btn_row)

	if _phase == Phase.TITLE:
		title.text = "JAYCE'S ZOMBIE ADVENTURE"
		title.add_theme_color_override("font_color", Color(0.98, 0.74, 0.22))
		body.text = (
			"3D Blender + Godot Edition! Start underground with only a shovel. Tunnel through randomized soil and rock layers, "
			+ "surface for food, medkits, wood, and ammo, uncover 6 weapon tiers, and rescue Shane, Dad, and Jim before Day 7 Extraction!\n\n"
			+ "iPad / Touch: Left stick Move & Climb · Tap earth to Dig or tap Zombies to Attack · Right buttons ATTACK (auto-aim), DIG, JUMP, ACTION & RLD · Tap Food, Med, Squad & Weapons on screen.\n"
			+ "Desktop: [A/D] Move · [W/S/Space] Climb/Jump · [L-Click] Dig/Attack · [R-Click] Quick-Dig · [E] Interact · [F] Squad · [G/H] Food/Med · [1-6] Weapons"
		)
		if _save_data["best_days"] > 0:
			body.text += "\n\nBest Run: %d Days · %d Kills · %dm Depth · %d Extractions" % [
				_save_data["best_days"], _save_data["best_kills"], _save_data["best_depth"], _save_data["extracted_count"]
			]
		var start_btn := Button.new()
		start_btn.text = "Start Digging"
		start_btn.custom_minimum_size = Vector2(180, 44)
		start_btn.pressed.connect(_start_new_run)
		btn_row.add_child(start_btn)
	elif _phase == Phase.PAUSED:
		title.text = "PAUSED"
		body.text = "Take a breather underground, Jayce."
		var res_btn := Button.new()
		res_btn.text = "Resume"
		res_btn.custom_minimum_size = Vector2(140, 40)
		res_btn.pressed.connect(func(): _set_phase(Phase.PLAYING))
		btn_row.add_child(res_btn)
		var rst_btn := Button.new()
		rst_btn.text = "Restart Run"
		rst_btn.custom_minimum_size = Vector2(140, 40)
		rst_btn.pressed.connect(_start_new_run)
		btn_row.add_child(rst_btn)
	elif _phase == Phase.VICTORY:
		title.text = "EXTRACTED!"
		title.add_theme_color_override("font_color", Color(0.29, 0.87, 0.50))
		body.text = "Jayce%s made it onto the Day 7 rescue helicopter!\n\nDays: %d · Kills: %d · Squad Rescued: %d/3 · Weapons: %d/6 · Max Depth: %dm" % [
			" and the squad" if rescued > 0 else "", _day, _kills, rescued, _unlocked_weapons.size(), _max_depth_m
		]
		var end_btn := Button.new()
		end_btn.text = "Continue in Endless Mode"
		end_btn.custom_minimum_size = Vector2(220, 42)
		end_btn.pressed.connect(func():
			_endless_mode = true
			_extraction_active = false
			_extraction_progress = 0.0
			_set_phase(Phase.PLAYING)
			_add_toast("ENDLESS MODE! Survive as long as you can!", Color(0.99, 0.88, 0.28))
		)
		btn_row.add_child(end_btn)
		var again_btn := Button.new()
		again_btn.text = "Play Again"
		again_btn.custom_minimum_size = Vector2(140, 42)
		again_btn.pressed.connect(_start_new_run)
		btn_row.add_child(again_btn)
	elif _phase == Phase.GAMEOVER:
		title.text = "OVERRUN"
		title.add_theme_color_override("font_color", Color(0.94, 0.27, 0.27))
		body.text = "The horde got Jayce on Day %d.\n\nKills: %d · Squad Rescued: %d/3 · Weapons: %d/6 · Max Depth: %dm" % [
			_day, _kills, rescued, _unlocked_weapons.size(), _max_depth_m
		]
		var try_btn := Button.new()
		try_btn.text = "Try Again"
		try_btn.custom_minimum_size = Vector2(160, 42)
		try_btn.pressed.connect(_start_new_run)
		btn_row.add_child(try_btn)


func _refresh_hud(_force: bool) -> void:
	_lbl_player_title.text = "JAYCE  |  KILLS: %d" % _kills
	_lbl_hp.text = "HEALTH: %d / %d" % [ceili(_p_hp), int(_p_max_hp)]
	_bar_hp.value = _p_hp
	_lbl_hunger.text = "HUNGER: %d / %d" % [ceili(_p_hunger), int(_p_max_hunger)]
	_bar_hunger.value = _p_hunger
	_btn_food.text = "Food %d" % _p_food
	_btn_food.disabled = (_p_food <= 0)
	_btn_med.text = "Med %d" % _p_medkits
	_btn_med.disabled = (_p_medkits <= 0)
	_lbl_resources.text = "Wood %d   |   Ammo %d" % [_p_wood, _p_ammo]

	_lbl_day.text = ("ENDLESS DAY %d" % _day) if _endless_mode else ("DAY %d / 7" % _day)
	var is_night := _day_time >= 0.65
	var is_dusk := _day_time >= 0.52 and _day_time < 0.65
	_lbl_phase.text = "BLOOD NIGHT" if is_night else ("DUSK APPROACHING" if is_dusk else "DAYLIGHT")
	_lbl_phase.add_theme_color_override("font_color", Color(0.99, 0.65, 0.65) if is_night else (Color(0.99, 0.73, 0.45) if is_dusk else Color(0.85, 0.88, 0.94)))
	_bar_day.value = _day_time
	_lbl_extract.visible = _extraction_active
	if _extraction_active:
		_lbl_extract.text = "HELIPAD ACTIVE! Hold zone: %d / 15s" % int(floor(_extraction_progress))

	_btn_touch.text = "Touch: ON" if _touch_controls.enabled else "Touch: OFF"
	_btn_mute.text = "Muted" if _sfx.muted else "SFX"
	var rescued := 0
	for i in range(_companions.size()):
		var c: Dictionary = _companions[i]
		var row := _squad_rows[i]
		var lbl: Label = row["label"]
		var bar: ProgressBar = row["bar"]
		if not c["rescued"]:
			lbl.text = "%s — TRAPPED BELOW" % c["profile"]["name"]
			bar.value = 0
		else:
			rescued += 1
			var status: String = "DOWN! [E]" if c["downed"] else str(GameConfig.WEAPONS[c["weapon"]]["short"])
			lbl.text = "%s — %s (%d/%d)" % [c["profile"]["name"], status, ceili(c["hp"]), int(c["max_hp"])]
			bar.max_value = c["max_hp"]
			bar.value = c["hp"]
	_lbl_power.text = "POWER x%d" % (1 + rescued)
	_btn_order.text = "Squad: %s" % ("FOLLOW" if _squad_order == "follow" else "HOLD")

	var toast_lines: PackedStringArray = []
	for t in _toasts:
		toast_lines.append(t["text"])
	_lbl_toasts.text = "\n".join(toast_lines)
	var prompt := _get_interact_prompt()
	_btn_prompt.visible = prompt != ""
	_btn_prompt.text = prompt
	_lbl_hint.visible = not _touch_controls.enabled

	var active_def: Dictionary = GameConfig.WEAPONS[_active_weapon]
	_touch_controls.interact_label = _short_interact_label(prompt)
	_touch_controls.show_reload = (
		active_def["category"] == "ranged"
		and _reload_timer <= 0.0
		and _p_ammo > 0
		and int(_magazines[_active_weapon]) < int(active_def["mag_size"])
	)

	for i in range(GameConfig.WEAPON_ORDER.size()):
		var wid: String = GameConfig.WEAPON_ORDER[i]
		var def: Dictionary = GameConfig.WEAPONS[wid]
		var btn: Button = _slot_buttons[i]["btn"]
		var unlocked := _unlocked_weapons.has(wid)
		var active := (_active_weapon == wid)
		if not unlocked:
			btn.text = "[%d] %s\nLocked" % [i + 1, def["short"]]
			btn.disabled = true
			btn.modulate = Color(1, 1, 1, 0.4)
		else:
			btn.disabled = false
			btn.modulate = Color(1.0, 0.90, 0.55, 1.0) if active else Color(1, 1, 1, 0.92)
			var sub := ""
			if def["category"] == "ranged":
				sub = "Reloading" if (_reload_timer > 0.0 and _reloading_weapon == wid) else ("%d/%d" % [_magazines[wid], def["mag_size"]])
			else:
				sub = ("Dig %.1fx" % def["dig_power"]) if def["dig_power"] >= 1.0 else "Melee"
			btn.text = "[%d] %s\n%s" % [i + 1, def["short"], sub]


func _on_screen_draw() -> void:
	if _phase != Phase.PLAYING:
		return
	var font := ThemeDB.fallback_font
	var vp_size := get_viewport().get_visible_rect().size

	# Subtle bright cyan chevron above Jayce for instant tracking
	var jayce_top := Vector3(_px, _py + 1.24 + sin(_elapsed * 4.5) * 0.05, 0.22)
	if not _camera.is_position_behind(jayce_top):
		var jsp := _camera.unproject_position(jayce_top)
		var tri := PackedVector2Array([
			jsp + Vector2(0, 5),
			jsp + Vector2(-5, -4),
			jsp + Vector2(5, -4),
		])
		_screen_draw.draw_colored_polygon(tri, Color(0.22, 0.94, 1.0, 0.92))

	# Companion nameplates & mini HP bars
	for c in _companions:
		if not c["rescued"] and not _companions_lit(c):
			continue
		var sp := _camera.unproject_position(Vector3(c["x"], c["y"] + 1.15, 0.0))
		if _camera.is_position_behind(Vector3(c["x"], c["y"] + 1.15, 0.0)):
			continue
		var label_txt: String = ("HELP %s [E]" % c["profile"]["name"].to_upper()) if c["downed"] else c["profile"]["name"].to_upper()
		var col := Color(0.97, 0.35, 0.35) if c["downed"] else Color(0.88, 0.96, 1.0)
		_screen_draw.draw_string(font, sp + Vector2(-28, 0), label_txt, HORIZONTAL_ALIGNMENT_CENTER, 56, 12, col)
		if c["rescued"] and not c["downed"]:
			var pct := clampf(float(c["hp"]) / float(c["max_hp"]), 0.0, 1.0)
			_screen_draw.draw_rect(Rect2(sp + Vector2(-18, 4), Vector2(36, 4)), Color(0, 0, 0, 0.7))
			_screen_draw.draw_rect(Rect2(sp + Vector2(-18, 4), Vector2(36.0 * pct, 4)), Color(0.14, 0.82, 0.38))

	# Floating combat & loot texts
	for ft in _floating_texts:
		var wpos := Vector3(ft["wx"], ft["wy"], 0.2)
		if _camera.is_position_behind(wpos):
			continue
		var sp := _camera.unproject_position(wpos)
		var col: Color = ft["color"]
		col.a = clampf(float(ft["life"]) / float(ft["max"]), 0.0, 1.0)
		_screen_draw.draw_string(font, sp + Vector2(-45, 0), ft["text"], HORIZONTAL_ALIGNMENT_CENTER, 90, 14 if ft["bold"] else 12, col)

	# Edge radar pings (SOS, CACHE, EXTRACT)
	var targets: Array[Dictionary] = []
	for c in _companions:
		if not c["rescued"]:
			targets.append({"wx": c["x"], "wy": c["y"] + 0.5, "label": "SOS %s" % c["profile"]["name"], "color": Color(0.22, 0.74, 0.97), "max_d": 26.0})
	for loot in _world.loot_spots:
		if not loot["opened"] and loot["kind"] == "buried_cache":
			targets.append({"wx": loot["wx"], "wy": loot["wy"] + 0.3, "label": "CACHE", "color": Color(0.98, 0.75, 0.14), "max_d": 16.0})
	if _extraction_active:
		targets.append({"wx": float(_world.helipad_tx) + 0.5, "wy": 0.8, "label": "EXTRACT", "color": Color(0.14, 0.82, 0.38), "max_d": 9999.0})

	for t in targets:
		var dist := Vector2(float(t["wx"]) - _px, float(t["wy"]) - _py).length()
		if dist > float(t["max_d"]):
			continue
		var sp := _camera.unproject_position(Vector3(t["wx"], t["wy"], 0.0))
		var on_screen := sp.x > 40 and sp.x < vp_size.x - 40 and sp.y > 70 and sp.y < vp_size.y - 70
		if on_screen and t["label"] != "EXTRACT":
			continue
		var cx := clampf(sp.x, 60.0, vp_size.x - 60.0)
		var cy := clampf(sp.y, 88.0, vp_size.y - 110.0)
		var rect := Rect2(Vector2(cx - 46, cy - 12), Vector2(92, 22))
		_screen_draw.draw_rect(rect, Color(0.06, 0.09, 0.16, 0.88))
		_screen_draw.draw_rect(rect, t["color"], false, 1.5)
		_screen_draw.draw_string(font, Vector2(cx - 44, cy + 4), "%s %dm" % [t["label"], int(round(dist))], HORIZONTAL_ALIGNMENT_CENTER, 88, 11, t["color"])


func _companions_lit(c: Dictionary) -> bool:
	var ct := GameConfig.world_to_tile(c["x"], c["y"] + 0.2)
	return _world.light[ct.y][ct.x] > 0
