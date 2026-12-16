"""Blender 5.3 procedural 3D asset generator for Jayce's Zombie Adventure.

Generates stylized multi-material PBR .glb models into godot/assets/models/.
Coordinate convention in Blender (exported with export_yup=True):
  +X = Right (entity forward direction)
  +Y = Into screen (Godot -Z)
  +Z = Up (Godot +Y)
"""

import math
import os
import random
import bpy


SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
OUT_DIR = os.path.join(PROJECT_ROOT, "godot", "assets", "models")
os.makedirs(OUT_DIR, exist_ok=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, roughness=0.65, metallic=0.0, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def assign_mat(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)


def add_box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), mat=None, bevel=0.02, segments=2):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (size[0], size[1], size[2])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        mod = obj.modifiers.new(name="Bevel", type="BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "NONE"
    if mat is not None:
        assign_mat(obj, mat)
    return obj


def add_cyl(name, radius, depth, loc=(0, 0, 0), rot=(0, 0, 0), mat=None, verts=14):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if mat is not None:
        assign_mat(obj, mat)
    return obj


def add_sphere(name, radius, loc=(0, 0, 0), scale=(1, 1, 1), mat=None, segs=12, rings=8):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if mat is not None:
        assign_mat(obj, mat)
    return obj


def add_cone(name, r1, r2, depth, loc=(0, 0, 0), rot=(0, 0, 0), mat=None, verts=10):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if mat is not None:
        assign_mat(obj, mat)
    return obj


def add_empty(name, loc=(0, 0, 0)):
    empty = bpy.data.objects.new(name, None)
    empty.location = loc
    bpy.context.collection.objects.link(empty)
    return empty


def join_objects(objs, target_name):
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    res = bpy.context.active_object
    res.name = target_name
    return res


def export_glb(filename, objs=None):
    bpy.ops.object.select_all(action="DESELECT")
    targets = objs if objs is not None else list(bpy.context.scene.objects)
    for o in targets:
        o.select_set(True)
    if targets:
        bpy.context.view_layer.objects.active = targets[0]
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
    )
    print(f"Exported {filename}")


# ---------------------------------------------------------------------------
# 1. TERRAIN TILES (1.0 x 1.2 x 1.0 in Blender -> 1.0 x 1.0 x 1.2 in Godot)
# ---------------------------------------------------------------------------

def build_terrain_tiles():
    rng = random.Random(42)

    # Grass
    reset_scene()
    m_dirt = make_mat("DirtSoil", (0.36, 0.21, 0.12), roughness=0.92)
    m_grass = make_mat("GrassTop", (0.14, 0.52, 0.18), roughness=0.78)
    m_blade = make_mat("GrassBlade", (0.22, 0.68, 0.24), roughness=0.72)
    parts = [
        add_box("Soil", (1.0, 1.2, 0.78), loc=(0, 0, -0.11), mat=m_dirt, bevel=0.02),
        add_box("Turf", (1.02, 1.22, 0.24), loc=(0, 0, 0.38), mat=m_grass, bevel=0.03),
    ]
    for i in range(6):
        bx = -0.36 + i * 0.14 + rng.uniform(-0.03, 0.03)
        by = rng.uniform(-0.42, 0.35)
        parts.append(add_cone(f"Blade{i}", 0.045, 0.005, 0.16, loc=(bx, by, 0.56), mat=m_blade, verts=5))
    join_objects(parts, "TileGrass")
    export_glb("tile_grass.glb")

    # Dirt
    reset_scene()
    m_soil = make_mat("DirtBody", (0.27, 0.16, 0.10), roughness=0.92)
    m_pebble = make_mat("DirtPebble", (0.17, 0.10, 0.06), roughness=0.88)
    parts = [add_box("Dirt", (1.0, 1.2, 1.0), mat=m_soil, bevel=0.025)]
    for i in range(7):
        px = rng.uniform(-0.36, 0.36)
        pz = rng.uniform(-0.36, 0.36)
        parts.append(add_sphere(f"Pebble{i}", rng.uniform(0.05, 0.09), loc=(px, -0.58, pz), scale=(1.2, 0.45, 0.9), mat=m_pebble, segs=8, rings=5))
    join_objects(parts, "TileDirt")
    export_glb("tile_dirt.glb")

    # Clay
    reset_scene()
    m_clay = make_mat("ClayBody", (0.35, 0.18, 0.14), roughness=0.84)
    m_streak = make_mat("ClayBand", (0.25, 0.12, 0.09), roughness=0.86)
    parts = [
        add_box("Clay", (1.0, 1.2, 1.0), mat=m_clay, bevel=0.025),
        add_box("Band1", (1.02, 1.22, 0.14), loc=(0, 0, 0.22), mat=m_streak, bevel=0.015),
        add_box("Band2", (1.02, 1.22, 0.12), loc=(0, 0, -0.24), mat=m_streak, bevel=0.015),
    ]
    join_objects(parts, "TileClay")
    export_glb("tile_clay.glb")

    # Rock
    reset_scene()
    m_rock = make_mat("RockBody", (0.28, 0.31, 0.36), roughness=0.76, metallic=0.08)
    m_chip = make_mat("RockFacet", (0.20, 0.22, 0.27), roughness=0.72, metallic=0.12)
    parts = [add_box("Rock", (1.0, 1.2, 1.0), mat=m_rock, bevel=0.04, segments=1)]
    for i in range(5):
        parts.append(add_box(
            f"Facet{i}",
            (rng.uniform(0.22, 0.38), 0.14, rng.uniform(0.20, 0.34)),
            loc=(rng.uniform(-0.28, 0.28), -0.55, rng.uniform(-0.28, 0.28)),
            rot=(0, rng.uniform(-0.4, 0.4), 0),
            mat=m_chip,
            bevel=0.02,
            segments=1,
        ))
    join_objects(parts, "TileRock")
    export_glb("tile_rock.glb")

    # Bunker Wall
    reset_scene()
    m_conc = make_mat("Concrete", (0.23, 0.27, 0.33), roughness=0.68, metallic=0.15)
    m_steel = make_mat("SteelPlate", (0.14, 0.17, 0.22), roughness=0.42, metallic=0.75)
    parts = [
        add_box("Concrete", (1.0, 1.2, 1.0), mat=m_conc, bevel=0.02),
        add_box("PlateFront", (0.78, 0.08, 0.78), loc=(0, -0.58, 0), mat=m_steel, bevel=0.015),
    ]
    for sx in (-0.28, 0.28):
        for sz in (-0.28, 0.28):
            parts.append(add_cyl(f"Bolt_{sx}_{sz}", 0.035, 0.06, loc=(sx, -0.62, sz), rot=(math.pi / 2, 0, 0), mat=m_conc, verts=8))
    join_objects(parts, "TileBunker")
    export_glb("tile_bunker.glb")

    # Bedrock
    reset_scene()
    m_bed = make_mat("Bedrock", (0.09, 0.11, 0.14), roughness=0.82, metallic=0.2)
    m_ore = make_mat("BedrockVein", (0.16, 0.19, 0.25), roughness=0.55, metallic=0.45)
    parts = [
        add_box("Bedrock", (1.0, 1.2, 1.0), mat=m_bed, bevel=0.05, segments=1),
        add_box("Vein", (0.65, 1.23, 0.22), rot=(0, 0.4, 0), mat=m_ore, bevel=0.02, segments=1),
    ]
    join_objects(parts, "TileBedrock")
    export_glb("tile_bedrock.glb")

    # Tunnel (deep recessed slate-charcoal wall + dark timber ladder behind Z=0)
    reset_scene()
    m_back = make_mat("TunnelWall", (0.05, 0.06, 0.09), roughness=0.98)
    m_wood = make_mat("Timber", (0.20, 0.15, 0.12), roughness=0.86)
    parts = [
        add_box("BackWall", (1.02, 0.22, 1.02), loc=(0, 0.62, 0), mat=m_back, bevel=0.0),
        add_box("RailL", (0.07, 0.08, 1.0), loc=(-0.24, 0.48, 0), mat=m_wood, bevel=0.01),
        add_box("RailR", (0.07, 0.08, 1.0), loc=(0.24, 0.48, 0), mat=m_wood, bevel=0.01),
        add_box("Rung1", (0.50, 0.06, 0.07), loc=(0, 0.45, -0.25), mat=m_wood, bevel=0.01),
        add_box("Rung2", (0.50, 0.06, 0.07), loc=(0, 0.45, 0.22), mat=m_wood, bevel=0.01),
    ]
    join_objects(parts, "TileTunnel")
    export_glb("tile_tunnel.glb")


# ---------------------------------------------------------------------------
# 2. CHARACTERS (feet at Z=0, standing +Z, facing +X, separate named limbs)
# ---------------------------------------------------------------------------

def build_human_rig(
    filename,
    shirt_color,
    pants_color,
    skin_color,
    hair_color,
    headlamp=False,
    cap_color=None,
    helmet_color=None,
    accent_color=None,
    emissive_trim=False,
    beard=False,
    medic_pack=False,
    backpack_color=None,
    scale_x=1.0,
    scale_z=1.0,
):
    reset_scene()
    m_shirt = make_mat("Shirt", shirt_color, roughness=0.65)
    m_sleeve = make_mat(
        "Sleeve",
        accent_color if accent_color is not None else shirt_color,
        roughness=0.55,
        emission=accent_color if (accent_color is not None and emissive_trim) else None,
        emission_strength=0.45 if emissive_trim else 0.0,
    )
    m_pants = make_mat("Pants", pants_color, roughness=0.78)
    m_skin = make_mat("Skin", skin_color, roughness=0.62)
    m_hair = make_mat("Hair", hair_color, roughness=0.75)
    m_boots = make_mat("Boots", (0.10, 0.09, 0.09), roughness=0.6)
    m_eye = make_mat("Eye", (0.05, 0.06, 0.08), roughness=0.3)

    # Legs (pivot at hip Z = 0.38)
    leg_l = join_objects([
        add_box("LegL_Upper", (0.12 * scale_x, 0.13, 0.32 * scale_z), loc=(0, 0.09, -0.16 * scale_z), mat=m_pants, bevel=0.02),
        add_box("BootL", (0.16 * scale_x, 0.14, 0.08 * scale_z), loc=(0.02, 0.09, -0.34 * scale_z), mat=m_boots, bevel=0.015),
    ], "LeftLeg")
    leg_l.location = (0, 0, 0.38 * scale_z)

    leg_r = join_objects([
        add_box("LegR_Upper", (0.12 * scale_x, 0.13, 0.32 * scale_z), loc=(0, -0.09, -0.16 * scale_z), mat=m_pants, bevel=0.02),
        add_box("BootR", (0.16 * scale_x, 0.14, 0.08 * scale_z), loc=(0.02, -0.09, -0.34 * scale_z), mat=m_boots, bevel=0.015),
    ], "RightLeg")
    leg_r.location = (0, 0, 0.38 * scale_z)

    # Body
    body_parts = [
        add_box("Torso", (0.24 * scale_x, 0.32 * scale_x, 0.34 * scale_z), loc=(0, 0, 0.55 * scale_z), mat=m_shirt, bevel=0.03),
    ]
    if accent_color is not None:
        m_trim = make_mat(
            "SafetyTrim",
            accent_color,
            roughness=0.45,
            emission=accent_color if emissive_trim else None,
            emission_strength=0.85 if emissive_trim else 0.0,
        )
        body_parts.append(add_box("ChestStripe", (0.26 * scale_x, 0.34 * scale_x, 0.07 * scale_z), loc=(0, 0, 0.54 * scale_z), mat=m_trim, bevel=0.01))
    if backpack_color is not None:
        m_pack = make_mat("Backpack", backpack_color, roughness=0.68)
        body_parts.append(add_box("Pack", (0.14, 0.24, 0.26 * scale_z), loc=(-0.17 * scale_x, 0, 0.56 * scale_z), mat=m_pack, bevel=0.025))
    if medic_pack:
        m_med = make_mat("MedPack", (0.85, 0.87, 0.89), roughness=0.5)
        m_cross = make_mat("MedCross", (0.82, 0.10, 0.10), roughness=0.4)
        body_parts.append(add_box("MedicBag", (0.14, 0.24, 0.25 * scale_z), loc=(-0.17 * scale_x, 0, 0.55 * scale_z), mat=m_med, bevel=0.02))
        body_parts.append(add_box("CrossV", (0.03, 0.05, 0.13), loc=(-0.24 * scale_x, 0, 0.55 * scale_z), mat=m_cross, bevel=0.005))
        body_parts.append(add_box("CrossH", (0.03, 0.13, 0.05), loc=(-0.24 * scale_x, 0, 0.55 * scale_z), mat=m_cross, bevel=0.005))
    join_objects(body_parts, "Body")

    # Head
    head_parts = [
        add_box("Skull", (0.22, 0.22, 0.22), loc=(0, 0, 0.83 * scale_z), mat=m_skin, bevel=0.035),
        add_box("EyeL", (0.03, 0.035, 0.035), loc=(0.11, 0.05, 0.84 * scale_z), mat=m_eye, bevel=0.004),
        add_box("EyeR", (0.03, 0.035, 0.035), loc=(0.11, -0.05, 0.84 * scale_z), mat=m_eye, bevel=0.004),
    ]
    if helmet_color is not None:
        m_helm = make_mat("MinerHelmet", helmet_color, roughness=0.35, metallic=0.15)
        head_parts.append(add_box("HelmetCrown", (0.27, 0.26, 0.12), loc=(0, 0, 0.93 * scale_z), mat=m_helm, bevel=0.035))
        head_parts.append(add_box("HelmetBrim", (0.15, 0.24, 0.035), loc=(0.14, 0, 0.89 * scale_z), mat=m_helm, bevel=0.012))
    elif cap_color is not None:
        m_cap = make_mat("Cap", cap_color, roughness=0.7)
        head_parts.append(add_box("CapCrown", (0.24, 0.24, 0.10), loc=(0, 0, 0.92 * scale_z), mat=m_cap, bevel=0.025))
        head_parts.append(add_box("CapBrim", (0.14, 0.22, 0.03), loc=(0.13, 0, 0.89 * scale_z), mat=m_cap, bevel=0.01))
    else:
        head_parts.append(add_box("HairTop", (0.24, 0.24, 0.09), loc=(-0.01, 0, 0.92 * scale_z), mat=m_hair, bevel=0.025))
        head_parts.append(add_box("HairBack", (0.08, 0.23, 0.16), loc=(-0.10, 0, 0.84 * scale_z), mat=m_hair, bevel=0.02))
    if beard:
        head_parts.append(add_box("Beard", (0.10, 0.21, 0.09), loc=(0.08, 0, 0.76 * scale_z), mat=m_hair, bevel=0.02))
    if headlamp:
        m_strap = make_mat("LampStrap", (0.15, 0.15, 0.17), roughness=0.6)
        m_glow = make_mat("LampLens", (1.0, 0.95, 0.65), roughness=0.2, emission=(1.0, 0.92, 0.55), emission_strength=4.5)
        head_parts.append(add_box("Strap", (0.28, 0.27, 0.04), loc=(0, 0, 0.91 * scale_z), mat=m_strap, bevel=0.01))
        head_parts.append(add_cyl("Headlamp", 0.05, 0.06, loc=(0.14, 0, 0.91 * scale_z), rot=(0, math.pi / 2, 0), mat=m_glow, verts=12))
    join_objects(head_parts, "Head")

    # Arms (pivot at shoulder Z = 0.67)
    arm_l = join_objects([
        add_box("ArmL_Mesh", (0.10, 0.10, 0.26 * scale_z), loc=(0, 0.21 * scale_x, -0.10 * scale_z), mat=m_sleeve, bevel=0.02),
        add_box("HandL", (0.08, 0.08, 0.08), loc=(0, 0.21 * scale_x, -0.24 * scale_z), mat=m_skin, bevel=0.015),
    ], "LeftArm")
    arm_l.location = (0, 0, 0.67 * scale_z)

    arm_r = join_objects([
        add_box("ArmR_Mesh", (0.10, 0.10, 0.26 * scale_z), loc=(0, -0.21 * scale_x, -0.10 * scale_z), mat=m_sleeve, bevel=0.02),
        add_box("HandR", (0.08, 0.08, 0.08), loc=(0, -0.21 * scale_x, -0.24 * scale_z), mat=m_skin, bevel=0.015),
    ], "RightArm")
    arm_r.location = (0, 0, 0.67 * scale_z)

    # WeaponMount empty attached cleanly in front of right hand
    mount = add_empty("WeaponMount", loc=(0.14, -0.18 * scale_x, -0.18 * scale_z))
    mount.parent = arm_r

    export_glb(filename)


def build_characters():
    # Jayce: high-visibility snow-white jacket, electric-cyan sleeves & trim, canary yellow miner helmet
    build_human_rig(
        "char_jayce.glb",
        shirt_color=(0.95, 0.97, 1.0),
        pants_color=(0.14, 0.17, 0.24),
        skin_color=(0.92, 0.75, 0.59),
        hair_color=(0.24, 0.13, 0.06),
        headlamp=True,
        helmet_color=(1.0, 0.84, 0.10),
        accent_color=(0.06, 0.88, 1.0),
        emissive_trim=True,
        backpack_color=(0.82, 0.88, 0.94),
        scale_x=1.08,
        scale_z=1.08,
    )
    # Shane: Jayce's brother, bright royal blue hoodie, crisp red cap
    build_human_rig(
        "char_shane.glb",
        shirt_color=(0.20, 0.60, 1.0),
        pants_color=(0.12, 0.15, 0.22),
        skin_color=(0.90, 0.72, 0.56),
        hair_color=(0.26, 0.14, 0.07),
        cap_color=(0.90, 0.18, 0.20),
        scale_x=0.98,
    )
    # Dad: bright slate/steel jacket, silver-white hair & beard, sturdy build
    build_human_rig(
        "char_dad.glb",
        shirt_color=(0.68, 0.74, 0.82),
        pants_color=(0.16, 0.18, 0.22),
        skin_color=(0.88, 0.69, 0.54),
        hair_color=(0.86, 0.88, 0.92),
        beard=True,
        scale_x=1.08,
        scale_z=1.04,
    )
    # Jim: bright emerald vest, tan cap, white/red medic pack
    build_human_rig(
        "char_jim.glb",
        shirt_color=(0.18, 0.78, 0.36),
        pants_color=(0.22, 0.20, 0.17),
        skin_color=(0.87, 0.68, 0.52),
        hair_color=(0.45, 0.28, 0.12),
        cap_color=(0.84, 0.72, 0.44),
        medic_pack=True,
    )


# ---------------------------------------------------------------------------
# 3. ZOMBIES
# ---------------------------------------------------------------------------

def build_zombie_rig(filename, skin_color, coat_color, scale_x=1.0, scale_z=1.0, helmet=False, crawler=False):
    reset_scene()
    m_skin = make_mat("ZSkin", skin_color, roughness=0.72)
    m_coat = make_mat("ZCoat", coat_color, roughness=0.84)
    m_pants = make_mat("ZPants", (0.14, 0.15, 0.19), roughness=0.86)
    m_eye = make_mat("ZEye", (1.0, 0.14, 0.10), roughness=0.2, emission=(1.0, 0.14, 0.10), emission_strength=5.5)

    if crawler:
        # Low crouched crawler rig
        join_objects([
            add_box("Torso", (0.42, 0.28, 0.18), loc=(-0.04, 0, 0.24), rot=(0, 0.22, 0), mat=m_coat, bevel=0.03),
        ], "Body")
        join_objects([
            add_box("Skull", (0.20, 0.20, 0.19), loc=(0.24, 0, 0.28), mat=m_skin, bevel=0.03),
            add_box("EyeL", (0.03, 0.04, 0.035), loc=(0.34, 0.05, 0.30), mat=m_eye, bevel=0.004),
            add_box("EyeR", (0.03, 0.04, 0.035), loc=(0.34, -0.05, 0.30), mat=m_eye, bevel=0.004),
        ], "Head")
        arm_l = join_objects([add_box("ArmL", (0.10, 0.09, 0.24), loc=(0.14, 0.17, -0.08), rot=(0, -0.6, 0), mat=m_skin, bevel=0.02)], "LeftArm")
        arm_l.location = (0.14, 0, 0.22)
        arm_r = join_objects([add_box("ArmR", (0.10, 0.09, 0.24), loc=(0.14, -0.17, -0.08), rot=(0, -0.6, 0), mat=m_skin, bevel=0.02)], "RightArm")
        arm_r.location = (0.14, 0, 0.22)
        leg_l = join_objects([add_box("LegL", (0.22, 0.10, 0.10), loc=(-0.22, 0.12, -0.06), mat=m_pants, bevel=0.02)], "LeftLeg")
        leg_l.location = (-0.18, 0, 0.14)
        leg_r = join_objects([add_box("LegR", (0.22, 0.10, 0.10), loc=(-0.22, -0.12, -0.06), mat=m_pants, bevel=0.02)], "RightLeg")
        leg_r.location = (-0.18, 0, 0.14)
        export_glb(filename)
        return

    leg_l = join_objects([
        add_box("LegL", (0.12 * scale_x, 0.13, 0.36 * scale_z), loc=(0, 0.09 * scale_x, -0.18 * scale_z), mat=m_pants, bevel=0.02),
    ], "LeftLeg")
    leg_l.location = (0, 0, 0.36 * scale_z)

    leg_r = join_objects([
        add_box("LegR", (0.12 * scale_x, 0.13, 0.36 * scale_z), loc=(0, -0.09 * scale_x, -0.18 * scale_z), mat=m_pants, bevel=0.02),
    ], "RightLeg")
    leg_r.location = (0, 0, 0.36 * scale_z)

    join_objects([
        add_box("Torso", (0.24 * scale_x, 0.33 * scale_x, 0.35 * scale_z), loc=(0, 0, 0.54 * scale_z), rot=(0, 0.12, 0), mat=m_coat, bevel=0.03),
    ], "Body")

    head_parts = [
        add_box("Skull", (0.22 * scale_x, 0.22 * scale_x, 0.22 * scale_z), loc=(0.04, 0, 0.82 * scale_z), mat=m_skin, bevel=0.035),
        add_box("EyeL", (0.03, 0.04, 0.04), loc=(0.15 * scale_x, 0.05, 0.84 * scale_z), mat=m_eye, bevel=0.004),
        add_box("EyeR", (0.03, 0.04, 0.04), loc=(0.15 * scale_x, -0.05, 0.84 * scale_z), mat=m_eye, bevel=0.004),
    ]
    if helmet:
        m_helm = make_mat("RiotHelmet", (0.18, 0.20, 0.24), roughness=0.45, metallic=0.6)
        head_parts.append(add_box("Helmet", (0.26 * scale_x, 0.26 * scale_x, 0.14 * scale_z), loc=(0.03, 0, 0.90 * scale_z), mat=m_helm, bevel=0.03))
    join_objects(head_parts, "Head")

    # Outstretched arms
    arm_l = join_objects([
        add_box("ArmL", (0.28 * scale_x, 0.10 * scale_x, 0.10 * scale_z), loc=(0.14 * scale_x, 0.20 * scale_x, 0), mat=m_skin, bevel=0.02),
    ], "LeftArm")
    arm_l.location = (0.02, 0, 0.64 * scale_z)

    arm_r = join_objects([
        add_box("ArmR", (0.28 * scale_x, 0.10 * scale_x, 0.10 * scale_z), loc=(0.14 * scale_x, -0.20 * scale_x, 0), mat=m_skin, bevel=0.02),
    ], "RightArm")
    arm_r.location = (0.02, 0, 0.64 * scale_z)

    export_glb(filename)


def build_zombies():
    build_zombie_rig("zombie_walker.glb", (0.44, 0.76, 0.40), (0.30, 0.34, 0.40))
    build_zombie_rig("zombie_runner.glb", (0.58, 0.88, 0.28), (0.62, 0.14, 0.14), scale_x=0.88, scale_z=0.95)
    build_zombie_rig("zombie_brute.glb", (0.38, 0.62, 0.26), (0.26, 0.28, 0.34), scale_x=1.28, scale_z=1.18, helmet=True)
    build_zombie_rig("zombie_crawler.glb", (0.50, 0.80, 0.30), (0.28, 0.31, 0.28), crawler=True)


# ---------------------------------------------------------------------------
# 4. WEAPONS (origin at grip, pointing along +X)
# ---------------------------------------------------------------------------

def build_weapons():
    # Shovel
    reset_scene()
    m_wood = make_mat("Wood", (0.45, 0.27, 0.13), roughness=0.75)
    m_steel = make_mat("Steel", (0.64, 0.68, 0.74), roughness=0.3, metallic=0.85)
    join_objects([
        add_cyl("Shaft", 0.022, 0.56, loc=(0.24, 0, 0), rot=(0, math.pi / 2, 0), mat=m_wood, verts=10),
        add_box("Handle", (0.06, 0.10, 0.03), loc=(-0.04, 0, 0), mat=m_steel, bevel=0.005),
        add_box("Blade", (0.20, 0.15, 0.025), loc=(0.56, 0, 0), mat=m_steel, bevel=0.008),
    ], "WeaponShovel")
    export_glb("wep_shovel.glb")

    # Fire Axe
    reset_scene()
    m_wood = make_mat("Hickory", (0.52, 0.33, 0.16), roughness=0.72)
    m_red = make_mat("AxeRed", (0.78, 0.14, 0.12), roughness=0.45, metallic=0.35)
    m_edge = make_mat("AxeEdge", (0.80, 0.84, 0.88), roughness=0.2, metallic=0.9)
    join_objects([
        add_box("Handle", (0.58, 0.035, 0.045), loc=(0.24, 0, 0), mat=m_wood, bevel=0.008),
        add_box("Head", (0.14, 0.05, 0.18), loc=(0.48, 0, 0.04), mat=m_red, bevel=0.01),
        add_box("Edge", (0.15, 0.02, 0.06), loc=(0.48, 0, 0.13), mat=m_edge, bevel=0.005),
        add_cone("Spike", 0.028, 0.004, 0.10, loc=(0.48, 0, -0.09), rot=(math.pi, 0, 0), mat=m_edge, verts=6),
    ], "WeaponAxe")
    export_glb("wep_axe.glb")

    # Katana
    reset_scene()
    m_hilt = make_mat("Hilt", (0.10, 0.10, 0.12), roughness=0.8)
    m_gold = make_mat("Tsuba", (0.86, 0.68, 0.18), roughness=0.3, metallic=0.9)
    m_blade = make_mat("KatanaBlade", (0.88, 0.92, 0.96), roughness=0.14, metallic=0.95)
    join_objects([
        add_cyl("Grip", 0.02, 0.18, loc=(0.04, 0, 0), rot=(0, math.pi / 2, 0), mat=m_hilt, verts=10),
        add_cyl("Guard", 0.05, 0.02, loc=(0.14, 0, 0), rot=(0, math.pi / 2, 0), mat=m_gold, verts=12),
        add_box("Blade", (0.62, 0.015, 0.045), loc=(0.46, 0, 0.01), mat=m_blade, bevel=0.004),
    ], "WeaponSword")
    export_glb("wep_sword.glb")

    # Pistol
    reset_scene()
    m_dark = make_mat("GunMetal", (0.16, 0.18, 0.22), roughness=0.35, metallic=0.85)
    m_poly = make_mat("Polymer", (0.08, 0.09, 0.10), roughness=0.75)
    join_objects([
        add_box("Grip", (0.06, 0.035, 0.12), loc=(0, 0, -0.04), rot=(0, -0.2, 0), mat=m_poly, bevel=0.006),
        add_box("Slide", (0.24, 0.04, 0.06), loc=(0.09, 0, 0.03), mat=m_dark, bevel=0.008),
    ], "WeaponPistol")
    export_glb("wep_pistol.glb")

    # Pump Shotgun
    reset_scene()
    m_wood = make_mat("Stock", (0.42, 0.22, 0.10), roughness=0.65)
    m_steel = make_mat("Barrel", (0.20, 0.22, 0.26), roughness=0.32, metallic=0.85)
    join_objects([
        add_box("Stock", (0.20, 0.045, 0.09), loc=(-0.07, 0, -0.02), rot=(0, 0.12, 0), mat=m_wood, bevel=0.01),
        add_box("Receiver", (0.18, 0.05, 0.07), loc=(0.09, 0, 0.02), mat=m_steel, bevel=0.008),
        add_cyl("Barrel", 0.018, 0.42, loc=(0.36, 0, 0.038), rot=(0, math.pi / 2, 0), mat=m_steel, verts=10),
        add_cyl("Tube", 0.015, 0.34, loc=(0.32, 0, 0.005), rot=(0, math.pi / 2, 0), mat=m_steel, verts=10),
        add_box("Pump", (0.14, 0.05, 0.045), loc=(0.28, 0, 0.0), mat=m_wood, bevel=0.008),
    ], "WeaponShotgun")
    export_glb("wep_shotgun.glb")

    # Assault Rifle
    reset_scene()
    m_body = make_mat("RifleBody", (0.14, 0.16, 0.18), roughness=0.4, metallic=0.75)
    m_olive = make_mat("RifleAccent", (0.18, 0.24, 0.18), roughness=0.6)
    join_objects([
        add_box("Stock", (0.18, 0.04, 0.09), loc=(-0.09, 0, 0.0), mat=m_olive, bevel=0.008),
        add_box("Receiver", (0.26, 0.048, 0.08), loc=(0.11, 0, 0.02), mat=m_body, bevel=0.008),
        add_box("Mag", (0.06, 0.036, 0.14), loc=(0.14, 0, -0.08), rot=(0, 0.2, 0), mat=m_olive, bevel=0.006),
        add_box("Optic", (0.10, 0.036, 0.04), loc=(0.10, 0, 0.075), mat=m_body, bevel=0.005),
        add_cyl("Barrel", 0.015, 0.34, loc=(0.38, 0, 0.03), rot=(0, math.pi / 2, 0), mat=m_body, verts=10),
        add_box("Handguard", (0.18, 0.05, 0.06), loc=(0.30, 0, 0.025), mat=m_olive, bevel=0.008),
    ], "WeaponRifle")
    export_glb("wep_rifle.glb")


# ---------------------------------------------------------------------------
# 5. PROPS & LANDMARKS (bottom at Z=0)
# ---------------------------------------------------------------------------

def build_props():
    # House (~4.6m wide)
    reset_scene()
    m_wall = make_mat("HouseWall", (0.28, 0.33, 0.40), roughness=0.82)
    m_roof = make_mat("HouseRoof", (0.15, 0.18, 0.23), roughness=0.78)
    m_board = make_mat("Board", (0.42, 0.25, 0.12), roughness=0.85)
    m_brick = make_mat("Chimney", (0.45, 0.22, 0.18), roughness=0.88)
    join_objects([
        add_box("MainWall", (4.4, 2.2, 2.2), loc=(0, 0, 1.1), mat=m_wall, bevel=0.03),
        add_box("RoofL", (2.7, 2.45, 0.18), loc=(-1.15, 0, 2.65), rot=(0, -0.45, 0), mat=m_roof, bevel=0.02),
        add_box("RoofR", (2.7, 2.45, 0.18), loc=(1.15, 0, 2.65), rot=(0, 0.45, 0), mat=m_roof, bevel=0.02),
        add_box("Door", (0.78, 0.12, 1.45), loc=(0, -1.08, 0.72), mat=m_board, bevel=0.02),
        add_box("WinL", (0.85, 0.12, 0.72), loc=(-1.25, -1.08, 1.25), mat=m_board, bevel=0.02),
        add_box("WinR", (0.85, 0.12, 0.72), loc=(1.25, -1.08, 1.25), mat=m_board, bevel=0.02),
        add_box("Chimney", (0.45, 0.45, 1.1), loc=(1.35, 0.35, 2.85), mat=m_brick, bevel=0.02),
    ], "PropHouse")
    export_glb("prop_house.glb")

    # Wrecked Car (~2.8m wide)
    reset_scene()
    m_car = make_mat("CarBody", (0.34, 0.39, 0.46), roughness=0.65, metallic=0.4)
    m_rust = make_mat("CarRust", (0.44, 0.24, 0.14), roughness=0.82, metallic=0.2)
    m_glass = make_mat("CarGlass", (0.08, 0.12, 0.16), roughness=0.25, metallic=0.3)
    m_tire = make_mat("Tire", (0.08, 0.08, 0.09), roughness=0.88)
    parts = [
        add_box("Chassis", (2.6, 1.25, 0.56), loc=(0, 0, 0.52), mat=m_car, bevel=0.06),
        add_box("Cabin", (1.45, 1.12, 0.48), loc=(-0.12, 0, 0.98), mat=m_car, bevel=0.06),
        add_box("RustPatch", (0.9, 1.27, 0.26), loc=(0.55, 0, 0.54), mat=m_rust, bevel=0.02),
        add_box("Glass", (1.28, 1.15, 0.32), loc=(-0.12, 0, 0.98), mat=m_glass, bevel=0.02),
    ]
    for wx in (-0.82, 0.82):
        for wy in (-0.60, 0.60):
            parts.append(add_cyl(f"Wheel_{wx}_{wy}", 0.28, 0.20, loc=(wx, wy, 0.28), rot=(math.pi / 2, 0, 0), mat=m_tire, verts=14))
    join_objects(parts, "PropCar")
    export_glb("prop_car.glb")

    # Tree (~2.7m tall)
    reset_scene()
    m_trunk = make_mat("Trunk", (0.30, 0.17, 0.08), roughness=0.9)
    m_leaf = make_mat("Needles", (0.10, 0.34, 0.15), roughness=0.8)
    join_objects([
        add_cyl("Trunk", 0.18, 1.1, loc=(0, 0, 0.55), mat=m_trunk, verts=10),
        add_cone("Tier1", 0.88, 0.15, 1.05, loc=(0, 0, 1.35), mat=m_leaf, verts=10),
        add_cone("Tier2", 0.70, 0.10, 0.95, loc=(0, 0, 1.92), mat=m_leaf, verts=10),
        add_cone("Tier3", 0.48, 0.02, 0.80, loc=(0, 0, 2.42), mat=m_leaf, verts=10),
    ], "PropTree")
    export_glb("prop_tree.glb")

    # Streetlamp
    reset_scene()
    m_iron = make_mat("Iron", (0.18, 0.21, 0.25), roughness=0.45, metallic=0.8)
    m_bulb = make_mat("Bulb", (1.0, 0.88, 0.48), roughness=0.2, emission=(1.0, 0.86, 0.42), emission_strength=3.2)
    join_objects([
        add_cyl("Base", 0.15, 0.24, loc=(0, 0, 0.12), mat=m_iron, verts=10),
        add_cyl("Pole", 0.06, 2.45, loc=(0, 0, 1.32), mat=m_iron, verts=10),
        add_box("Arm", (0.55, 0.08, 0.08), loc=(0.24, 0, 2.52), mat=m_iron, bevel=0.01),
        add_box("Housing", (0.24, 0.18, 0.08), loc=(0.46, 0, 2.47), mat=m_iron, bevel=0.01),
        add_sphere("Light", 0.10, loc=(0.46, 0, 2.38), mat=m_bulb, segs=10, rings=6),
    ], "PropLamp")
    export_glb("prop_lamp.glb")

    # Helipad (~4.8m wide)
    reset_scene()
    m_pad = make_mat("PadConcrete", (0.22, 0.25, 0.30), roughness=0.78)
    m_yel = make_mat("PadHazard", (0.90, 0.68, 0.10), roughness=0.45)
    m_white = make_mat("PadH", (0.92, 0.94, 0.96), roughness=0.5)
    m_flare = make_mat("FlareGlow", (0.15, 0.95, 0.45), roughness=0.2, emission=(0.15, 1.0, 0.45), emission_strength=3.5)
    parts = [
        add_cyl("Slab", 2.35, 0.20, loc=(0, 0, 0.10), mat=m_pad, verts=8),
        add_cyl("Rim", 2.42, 0.12, loc=(0, 0, 0.06), mat=m_yel, verts=8),
        add_box("H_Left", (0.25, 1.4, 0.05), loc=(-0.55, 0, 0.21), mat=m_white, bevel=0.01),
        add_box("H_Right", (0.25, 1.4, 0.05), loc=(0.55, 0, 0.21), mat=m_white, bevel=0.01),
        add_box("H_Bar", (1.2, 0.26, 0.05), loc=(0, 0, 0.21), mat=m_white, bevel=0.01),
    ]
    for fx in (-2.0, 2.0):
        parts.append(add_cyl(f"Beacon_{fx}", 0.10, 0.22, loc=(fx, -0.75, 0.20), mat=m_flare, verts=8))
    join_objects(parts, "PropHelipad")
    export_glb("prop_helipad.glb")

    # Rescue Helicopter (with separate MainRotor & TailRotor for spinning)
    reset_scene()
    m_heli = make_mat("HeliOlive", (0.12, 0.36, 0.18), roughness=0.48, metallic=0.25)
    m_cockpit = make_mat("HeliGlass", (0.24, 0.72, 0.92), roughness=0.15, metallic=0.2, emission=(0.1, 0.3, 0.4), emission_strength=0.6)
    m_metal = make_mat("HeliMetal", (0.35, 0.38, 0.42), roughness=0.35, metallic=0.8)
    m_rotor = make_mat("HeliRotor", (0.12, 0.12, 0.14), roughness=0.4, metallic=0.6)

    join_objects([
        add_box("Cabin", (2.1, 1.05, 0.95), loc=(0, 0, 0.72), mat=m_heli, bevel=0.16),
        add_box("Cockpit", (0.85, 0.92, 0.56), loc=(0.82, 0, 0.76), mat=m_cockpit, bevel=0.12),
        add_box("TailBoom", (1.85, 0.28, 0.28), loc=(-1.75, 0, 0.88), mat=m_heli, bevel=0.05),
        add_box("TailFin", (0.38, 0.12, 0.58), loc=(-2.58, 0, 1.12), mat=m_heli, bevel=0.03),
        add_cyl("SkidL", 0.05, 2.2, loc=(0.05, 0.52, 0.06), rot=(0, math.pi / 2, 0), mat=m_metal, verts=8),
        add_cyl("SkidR", 0.05, 2.2, loc=(0.05, -0.52, 0.06), rot=(0, math.pi / 2, 0), mat=m_metal, verts=8),
        add_cyl("Strut1", 0.035, 0.35, loc=(0.55, 0.45, 0.22), mat=m_metal, verts=8),
        add_cyl("Strut2", 0.035, 0.35, loc=(-0.55, 0.45, 0.22), mat=m_metal, verts=8),
        add_cyl("Strut3", 0.035, 0.35, loc=(0.55, -0.45, 0.22), mat=m_metal, verts=8),
        add_cyl("Strut4", 0.035, 0.35, loc=(-0.55, -0.45, 0.22), mat=m_metal, verts=8),
        add_cyl("Mast", 0.08, 0.28, loc=(0, 0, 1.32), mat=m_metal, verts=10),
    ], "Fuselage")

    main_rotor = join_objects([
        add_box("MainBladeA", (3.8, 0.16, 0.03), loc=(0, 0, 0), mat=m_rotor, bevel=0.005),
        add_box("MainBladeB", (0.16, 3.8, 0.03), loc=(0, 0, 0), mat=m_rotor, bevel=0.005),
    ], "MainRotor")
    main_rotor.location = (0, 0, 1.46)

    tail_rotor = join_objects([
        add_box("TailBlade", (0.72, 0.04, 0.08), loc=(0, 0, 0), mat=m_rotor, bevel=0.005),
    ], "TailRotor")
    tail_rotor.location = (-2.62, -0.14, 1.15)

    export_glb("prop_chopper.glb")

    # Surface Crate
    reset_scene()
    m_crate = make_mat("CrateWood", (0.56, 0.34, 0.14), roughness=0.78)
    m_trim = make_mat("CrateTrim", (0.34, 0.20, 0.08), roughness=0.7)
    join_objects([
        add_box("CrateBody", (0.64, 0.64, 0.64), loc=(0, 0, 0.32), mat=m_crate, bevel=0.02),
        add_box("StrapX", (0.68, 0.68, 0.10), loc=(0, 0, 0.32), mat=m_trim, bevel=0.01),
        add_box("StrapTop", (0.68, 0.68, 0.07), loc=(0, 0, 0.61), mat=m_trim, bevel=0.01),
    ], "PropCrate")
    export_glb("prop_crate.glb")

    # Airdrop (with separate Parachute child)
    reset_scene()
    m_blue = make_mat("DropBlue", (0.06, 0.56, 0.88), roughness=0.45, metallic=0.25)
    m_band = make_mat("DropYellow", (0.95, 0.78, 0.12), roughness=0.4, emission=(0.5, 0.4, 0.05), emission_strength=0.4)
    m_chute = make_mat("ChuteOrange", (0.96, 0.42, 0.08), roughness=0.75)
    m_cord = make_mat("Cord", (0.85, 0.85, 0.85), roughness=0.6)

    join_objects([
        add_box("DropBox", (0.72, 0.72, 0.66), loc=(0, 0, 0.33), mat=m_blue, bevel=0.03),
        add_box("DropStripe", (0.75, 0.75, 0.14), loc=(0, 0, 0.33), mat=m_band, bevel=0.01),
    ], "DropCrate")

    chute = join_objects([
        add_sphere("Canopy", 0.65, loc=(0, 0, 1.48), scale=(1.0, 0.8, 0.48), mat=m_chute, segs=12, rings=6),
        add_cyl("CordL", 0.014, 0.95, loc=(-0.38, 0, 1.02), rot=(0, -0.35, 0), mat=m_cord, verts=6),
        add_cyl("CordR", 0.014, 0.95, loc=(0.38, 0, 1.02), rot=(0, 0.35, 0), mat=m_cord, verts=6),
    ], "Parachute")
    void = chute
    del void
    export_glb("prop_airdrop.glb")

    # Buried Weapon Cache Chest
    reset_scene()
    m_chest = make_mat("ChestBody", (0.36, 0.20, 0.09), roughness=0.58, metallic=0.25)
    m_gold = make_mat("ChestGold", (0.96, 0.74, 0.14), roughness=0.28, metallic=0.85, emission=(0.95, 0.72, 0.12), emission_strength=1.4)
    join_objects([
        add_box("Base", (0.72, 0.56, 0.40), loc=(0, 0, 0.20), mat=m_chest, bevel=0.025),
        add_box("Lid", (0.76, 0.60, 0.16), loc=(0, 0, 0.46), mat=m_chest, bevel=0.03),
        add_box("GoldBand", (0.78, 0.62, 0.09), loc=(0, 0, 0.39), mat=m_gold, bevel=0.01),
        add_box("Lock", (0.14, 0.10, 0.16), loc=(0, -0.30, 0.36), mat=m_gold, bevel=0.015),
    ], "PropChest")
    export_glb("prop_chest.glb")

    # Surface Tunnel Hatch (hinged at X=-0.48, Z=0.45 for clean opening rotation)
    reset_scene()
    m_wood = make_mat("HatchWood", (0.48, 0.27, 0.10), roughness=0.72)
    m_iron = make_mat("HatchIron", (0.24, 0.26, 0.30), roughness=0.4, metallic=0.8)
    join_objects([
        add_box("DoorSlab", (0.96, 1.12, 0.14), loc=(0.48, 0, 0), mat=m_wood, bevel=0.02),
        add_box("StrapA", (0.98, 0.14, 0.16), loc=(0.48, -0.28, 0), mat=m_iron, bevel=0.01),
        add_box("StrapB", (0.98, 0.14, 0.16), loc=(0.48, 0.28, 0), mat=m_iron, bevel=0.01),
        add_box("Handle", (0.14, 0.24, 0.06), loc=(0.82, 0, 0.09), mat=m_iron, bevel=0.01),
    ], "PropHatch")
    export_glb("prop_hatch.glb")


def main():
    build_terrain_tiles()
    build_characters()
    build_zombies()
    build_weapons()
    build_props()
    print(f"All assets generated in {OUT_DIR}")


if __name__ == "__main__":
    main()
