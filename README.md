# Jayce's Zombie Adventure

A 2.5D side-view underground zombie survival web game built with **Blender 5.3** (3D `.glb` assets) and **Godot 4.7.2** (real-time 3D lighting, shadows, bloom, fog-of-war, procedural SFX, and WebGL2 export).

**Play Live:** https://stoverptsi.github.io/jayces-zombie-adventure/

## Visual & Gameplay Features

- **Blender 5.3 3D Asset Pipeline ([`blender/generate_assets.py`](blender/generate_assets.py)):**
  - Multi-material beveled terrain blocks (Grass, Dirt, Clay, Rock, Bunker Wall, Bedrock, Timbered Tunnel Shafts)
  - Stylized 3D character rigs for **Jayce** (with glowing headlamp), **Shane**, **Dad**, and **Jim**
  - 4 distinct 3D zombie rigs (**Walker**, **Runner**, **Brute**, **Crawler**) with glowing red eyes
  - 6 3D weapon models (**Shovel**, **Fire Axe**, **Katana**, **9mm Pistol**, **Pump Shotgun**, **Assault Rifle**)
  - 3D surface landmarks, crates, parachuting airdrops, glowing weapon chests, hinged tunnel hatches, and the Day 7 rescue helicopter
- **Full Run Randomization:** Every run randomizes Jayce's starting hatch & bunker, underground strata, Extraction Helipad, surface crates/landmarks, shuffled family depth order (**Shane**, **Dad**, **Jim**), and all 11 buried weapon caches.
- **Day 7 Extraction + Endless Mode:** Reach and hold the surface Helipad for 15 seconds on Day 7 to extract, then optionally continue into Endless Mode.

## Controls

### iPad / Touchscreen (Auto-Enabled, Toggleable via HUD `Touch` button)

| Touch Control | Action |
| :--- | :--- |
| **Left Virtual Thumbstick** | Move left/right, climb up/down tunnels, push high to jump |
| **Tap/Hold Directly on Earth** | Dig that tile with your best digging tool |
| **Tap/Hold on Open Area / Zombie** | Aim and attack/shoot toward your finger |
| **`ATTACK` Button** | Auto-aim & attack/fire at nearest visible zombie |
| **`DIG` Button** | Dig in the direction you're pushing the thumbstick (or facing) |
| **`JUMP` Button** | Jump on surface / climb up tunnels |
| **`ACTION` Button** | Appears near loot, chests, hatches, or Shane/Dad/Jim (**RESCUE**, **REVIVE**, **LOOT**, **CHEST**, **HATCH**) |
| **`RLD` Button** | Reload ranged weapon when magazine isn't full |
| **HUD Buttons** | Tap **Food**, **Med**, **Squad: FOLLOW/HOLD**, **Weapons 1–6**, **SFX**, **Pause** |

### Desktop (Keyboard & Mouse)

| Key / Input | Action |
| :--- | :--- |
| `A` / `D` (or Left/Right) | Move left / right |
| `W` / `S` / `Space` | Climb tunnel shafts / Jump |
| **Left Click** | Dig (with Shovel/Axe) or Attack |
| **Right Click** | Quick-dig anytime with best digging tool |
| `E` | Loot crates, Rescue/Revive squad, Build or Toggle Hatch |
| `F` | Toggle Squad Order (**Follow Jayce** / **Hold Position**) |
| `1` – `6` or Scroll Wheel | Switch weapon |
| `R` | Reload ranged weapon |
| `G` / `H` | Eat Food / Use Medkit |
| `M` / `Esc` | Mute SFX / Pause |

## Regenerating Assets & Running Locally

Regenerate all `.glb` models in `godot/assets/models/` using Blender 5.3:

```bash
blender --background --python blender/generate_assets.py
```

Open `godot/project.godot` in Godot 4.7.2, or run the headless verification test:

```bash
godot_console --headless --path godot --import
godot_console --headless --path godot --script res://scripts/self_test.gd
```
