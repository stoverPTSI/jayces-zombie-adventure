class_name EntityFactory
extends Node

var _scenes: Dictionary = {}
var _flash_mat: StandardMaterial3D


func _ready() -> void:
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 1.0, 1.0)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.85, 0.85)
	_flash_mat.emission_energy_multiplier = 2.0


func load_scene(path: String) -> PackedScene:
	if _scenes.has(path):
		return _scenes[path]
	var ps := load(path) as PackedScene
	if ps != null:
		_scenes[path] = ps
	return ps


func extract_mesh(path: String) -> Mesh:
	var ps := load_scene(path)
	if ps == null:
		return null
	var inst := ps.instantiate()
	var found := _find_mesh_recursive(inst)
	inst.queue_free()
	return found


func _find_mesh_recursive(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null:
		return node.mesh
	for child in node.get_children():
		var m := _find_mesh_recursive(child)
		if m != null:
			return m
	return null


func spawn_character_rig(
	model_path: String,
	weapon_id: String = "",
	outline_color: Color = Color(0, 0, 0, 0),
	outline_width: float = 0.025,
) -> Dictionary:
	var ps := load_scene(model_path)
	var root := Node3D.new()
	var model: Node3D = ps.instantiate() if ps != null else Node3D.new()
	root.add_child(model)

	if outline_color.a > 0.0:
		var outline_mat := StandardMaterial3D.new()
		outline_mat.cull_mode = BaseMaterial3D.CULL_FRONT
		outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		outline_mat.grow = true
		outline_mat.grow_amount = outline_width
		outline_mat.albedo_color = outline_color
		_apply_outline_recursive(model, outline_mat)

	var rig := {
		"root": root,
		"model": model,
		"body": model.find_child("Body", true, false) as Node3D,
		"head": model.find_child("Head", true, false) as Node3D,
		"arm_l": model.find_child("LeftArm", true, false) as Node3D,
		"arm_r": model.find_child("RightArm", true, false) as Node3D,
		"leg_l": model.find_child("LeftLeg", true, false) as Node3D,
		"leg_r": model.find_child("RightLeg", true, false) as Node3D,
		"weapon_mount": model.find_child("WeaponMount", true, false) as Node3D,
		"weapon_id": "",
		"weapon_node": null,
	}
	if weapon_id != "":
		equip_weapon(rig, weapon_id)
	return rig


func equip_weapon(rig: Dictionary, weapon_id: String) -> void:
	if rig.get("weapon_id", "") == weapon_id:
		return
	rig["weapon_id"] = weapon_id
	var old_w: Node = rig.get("weapon_node", null)
	if old_w != null and is_instance_valid(old_w):
		old_w.queue_free()
		rig["weapon_node"] = null
	var mount: Node3D = rig.get("weapon_mount", null)
	if mount == null or not GameConfig.WEAPONS.has(weapon_id):
		return
	var ps := load_scene(GameConfig.WEAPONS[weapon_id]["model"])
	if ps != null:
		var w_inst := ps.instantiate() as Node3D
		w_inst.scale = Vector3(1.1, 1.1, 1.1)
		mount.add_child(w_inst)
		rig["weapon_node"] = w_inst


func animate_rig(
	rig: Dictionary,
	facing: int,
	walk_phase: float,
	is_moving: bool,
	swing_t: float,
	downed: bool = false,
	is_zombie: bool = false,
	is_crawler: bool = false,
	hit_flash: bool = false,
	dt: float = 0.016,
) -> void:
	var model: Node3D = rig["model"]
	if downed:
		model.rotation.y = lerpf(model.rotation.y, 0.0 if facing >= 0 else PI, minf(1.0, dt * 14.0))
		model.rotation.z = lerpf(model.rotation.z, -PI * 0.48, minf(1.0, dt * 10.0))
		model.position.y = 0.14
		return
	model.rotation.z = lerpf(model.rotation.z, 0.0, minf(1.0, dt * 14.0))
	model.position.y = 0.0

	var target_yaw := 0.0 if facing >= 0 else PI
	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, minf(1.0, dt * 18.0))

	var stride := sin(walk_phase) * (0.55 if is_moving else 0.04)
	var leg_l: Node3D = rig.get("leg_l", null)
	var leg_r: Node3D = rig.get("leg_r", null)
	var arm_l: Node3D = rig.get("arm_l", null)
	var arm_r: Node3D = rig.get("arm_r", null)

	if leg_l != null:
		leg_l.rotation.z = stride
	if leg_r != null:
		leg_r.rotation.z = -stride

	if is_zombie:
		if is_crawler:
			if arm_l != null:
				arm_l.rotation.z = stride * 0.6
			if arm_r != null:
				arm_r.rotation.z = -stride * 0.6
		else:
			var sham := sin(walk_phase * 0.7) * 0.15
			if arm_l != null:
				arm_l.rotation.z = 0.15 + sham
			if arm_r != null:
				arm_r.rotation.z = 0.15 - sham
	else:
		if arm_l != null:
			arm_l.rotation.z = -stride * 0.75
		if arm_r != null:
			if swing_t > 0.0:
				var swing_p := sin((swing_t / 0.16) * PI)
				arm_r.rotation.z = -0.35 + swing_p * 1.45
			else:
				arm_r.rotation.z = 0.45 + stride * 0.35

	if is_zombie:
		_set_flash_recursive(model, _flash_mat if hit_flash else null)


func _set_flash_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		node.material_override = mat
	for ch in node.get_children():
		_set_flash_recursive(ch, mat)


func _apply_outline_recursive(node: Node, mat: Material) -> void:
	if node.name == "WeaponMount":
		return
	if node is MeshInstance3D:
		node.material_overlay = mat
	for ch in node.get_children():
		_apply_outline_recursive(ch, mat)
