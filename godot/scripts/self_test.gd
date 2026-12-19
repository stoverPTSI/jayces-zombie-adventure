extends SceneTree


func _initialize() -> void:
	var models := [
		"tile_grass.glb", "tile_dirt.glb", "tile_clay.glb", "tile_rock.glb",
		"tile_bunker.glb", "tile_bedrock.glb", "tile_tunnel.glb",
		"char_jayce.glb", "char_shane.glb", "char_dad.glb", "char_jim.glb",
		"zombie_walker.glb", "zombie_runner.glb", "zombie_brute.glb", "zombie_crawler.glb",
		"wep_shovel.glb", "wep_axe.glb", "wep_sword.glb", "wep_pistol.glb", "wep_shotgun.glb", "wep_rifle.glb",
		"prop_house.glb", "prop_car.glb", "prop_tree.glb", "prop_lamp.glb", "prop_helipad.glb",
		"prop_chopper.glb", "prop_crate.glb", "prop_airdrop.glb", "prop_chest.glb", "prop_hatch.glb",
	]
	for m in models:
		var path := "res://assets/models/%s" % m
		var ps := load(path) as PackedScene
		if ps == null:
			push_error("Failed to load model: " + path)
			quit(1)
			return
	print("Verified all %d Blender GLB models load cleanly." % models.size())

	for i in range(1, 6):
		var w := WorldData.new()
		var comps: PackedStringArray = []
		for ch in w.chambers:
			comps.append("%s@(%d,%d)" % [ch["companion_id"], ch["tx"], ch["ty"]])
		var caches: PackedStringArray = []
		for l in w.loot_spots:
			if l["kind"] == "buried_cache":
				var lt := GameConfig.world_to_tile(l["wx"], l["wy"] + 0.15)
				caches.append("%s@(%d,%d)" % [l["weapon"], lt.x, lt.y])
				if caches.size() >= 3:
					break
		print("Run %d: start=(%d,%d) helipad=%d | family=[%s] | caches=[%s]" % [
			i, w.start_tx, w.start_floor_ty, w.helipad_tx, ", ".join(comps), ", ".join(caches)
		])

	var tc := TouchControls.new()
	if tc == null:
		push_error("Failed to instantiate TouchControls")
		quit(1)
		return
	tc.free()
	print("TouchControls instantiated cleanly.")

	var main_ps := load("res://scenes/Main.tscn") as PackedScene
	if main_ps == null:
		push_error("Failed to load res://scenes/Main.tscn")
		quit(1)
		return
	var inst := main_ps.instantiate()
	if inst == null:
		push_error("Failed to instantiate Main.tscn")
		quit(1)
		return
	root.add_child(inst)
	await process_frame
	inst.queue_free()
	print("Main.tscn _ready() and first frame ran cleanly.")
	quit(0)
