# Jayce's Zombie Adventure

A 2D side-view underground zombie survival web game built with TypeScript, HTML5 Canvas, and Vite.

**Play Live:** https://stoverptsi.github.io/jayces-zombie-adventure/

## Gameplay Overview

- **Dig Underground to Survive:** Start with only a shovel and tunnel through Topsoil, Clay, and Deep Rock while zombies roam above.
- **Surface for Supplies:** Breach the surface for supply crates and morning airdrops containing Food, Medkits, Wood, and Ammo, then seal your shafts with reinforced Tunnel Hatches (`[E]`).
- **Weapon Progression Ladder:** Discover buried weapon caches to unlock and upgrade through 6 tiers:
  1. **Shovel** (start)
  2. **Fire Axe** (faster digging + cleave)
  3. **Katana** (fast crits)
  4. **9mm Pistol**
  5. **Pump Shotgun**
  6. **Assault Rifle**
- **Rescue the Family Squad:** Locate and rescue **Shane** (brother), **Dad**, and **Jim** in underground pockets. They follow or hold position (`[F]`), fight alongside you automatically, and equip spare weapons you uncover!
- **Day 7 Extraction + Endless Mode:** Survive to Day 7 to activate the surface Extraction Helipad, hold out for 15 seconds to extract, and optionally continue into Endless Mode.

## Controls

| Key / Input | Action |
| :--- | :--- |
| `A` / `D` (or Left/Right) | Move left / right |
| `W` / `S` (or Up/Down) | Climb tunnels / Jump |
| **Left Click** | Dig (with Shovel/Axe) or Attack |
| **Right Click** | Quick-dig anytime with best digging tool |
| `E` | Loot crates, Rescue/Revive squad, Build or Toggle Hatch |
| `F` | Toggle Squad Order (**Follow Jayce** / **Hold Position**) |
| `1` – `6` or Scroll Wheel | Switch weapon |
| `R` | Reload ranged weapon |
| `G` / `H` | Eat Food / Use Medkit |
| `M` / `Esc` | Mute SFX / Pause |

## Local Development

```bash
npm install
npm run dev
```

Build for production:

```bash
npm run build
```
