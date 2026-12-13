import {
  LootSpot,
  Projectile,
  SURFACE_Y,
  TILE_SIZE,
  TileType,
  WORLD_H,
  WORLD_W,
} from './types';
import { World } from './World';
import { Player } from './Player';
import { Companion } from './Companion';
import { Zombie } from './Zombie';
import { ParticleSystem } from './Particles';
import { WEAPONS } from './Weapons';

export interface RenderContextData {
  world: World;
  player: Player;
  companions: Companion[];
  zombies: Zombie[];
  projectiles: Projectile[];
  particles: ParticleSystem;
  cameraX: number;
  cameraY: number;
  dayTime: number; // 0..1 (0..0.65 day, 0.65..1.0 night)
  day: number;
  extractionActive: boolean;
  extractionProgress: number; // 0..15
  hoverTile: { tx: number; ty: number; inRange: boolean } | null;
  shakeAmount: number;
  elapsed: number;
}

export class Renderer {
  private readonly ctx: CanvasRenderingContext2D;

  constructor(private readonly canvas: HTMLCanvasElement) {
    const context = canvas.getContext('2d');
    if (!context) {
      throw new Error('Could not initialize 2D context');
    }
    this.ctx = context;
  }

  render(data: RenderContextData): void {
    const ctx = this.ctx;
    const w = this.canvas.width;
    const h = this.canvas.height;
    const { world, player, dayTime, elapsed } = data;

    const shakeX = data.shakeAmount > 0 ? (Math.random() - 0.5) * data.shakeAmount : 0;
    const shakeY = data.shakeAmount > 0 ? (Math.random() - 0.5) * data.shakeAmount : 0;
    const camX = Math.round(data.cameraX + shakeX);
    const camY = Math.round(data.cameraY + shakeY);

    ctx.save();
    this.drawSky(ctx, w, h, dayTime, camX, camY, elapsed);

    ctx.translate(-camX, -camY);

    // Visible tile bounds
    const startTx = Math.max(0, Math.floor(camX / TILE_SIZE) - 1);
    const endTx = Math.min(WORLD_W - 1, Math.ceil((camX + w) / TILE_SIZE) + 1);
    const startTy = Math.max(0, Math.floor(camY / TILE_SIZE) - 1);
    const endTy = Math.min(WORLD_H - 1, Math.ceil((camY + h) / TILE_SIZE) + 1);

    // Draw surface landmarks behind entities
    this.drawLandmarks(ctx, world, data.extractionActive, elapsed);

    // Draw world tiles
    for (let ty = startTy; ty <= endTy; ty++) {
      for (let tx = startTx; tx <= endTx; tx++) {
        this.drawTile(ctx, world, tx, ty, dayTime);
      }
    }

    // Extraction chopper hovering on Day 7
    if (data.extractionActive) {
      this.drawChopper(ctx, (world.helipadTx + 0.5) * TILE_SIZE, SURFACE_Y * TILE_SIZE - 84, elapsed);
    }

    // Loot spots
    for (const loot of world.lootSpots) {
      this.drawLoot(ctx, loot, world, elapsed);
    }

    // Hover dig cursor highlight
    if (data.hoverTile && data.hoverTile.inRange) {
      const { tx, ty } = data.hoverTile;
      if (world.isDiggable(tx, ty)) {
        ctx.strokeStyle = 'rgba(250, 204, 21, 0.85)';
        ctx.lineWidth = 2;
        ctx.strokeRect(tx * TILE_SIZE + 1, ty * TILE_SIZE + 1, TILE_SIZE - 2, TILE_SIZE - 2);
      }
    }

    // Companions (unrescued in lit chambers + rescued)
    for (const c of data.companions) {
      const cTx = Math.floor(c.x / TILE_SIZE);
      const cTy = Math.floor((c.y - 10) / TILE_SIZE);
      if (c.rescued || world.light[cTy]?.[cTx] > 0) {
        this.drawCompanion(ctx, c, elapsed);
      }
    }

    // Zombies
    for (const z of data.zombies) {
      const zTx = Math.floor(z.x / TILE_SIZE);
      const zTy = Math.floor((z.y - 10) / TILE_SIZE);
      if (zTy <= SURFACE_Y || (world.light[zTy]?.[zTx] ?? 0) === 2) {
        this.drawZombie(ctx, z, dayTime >= 0.65);
      }
    }

    // Jayce (Player)
    this.drawPlayer(ctx, player, elapsed);

    // Slash arcs
    for (const s of data.particles.slashes) {
      const alpha = s.life / s.maxLife;
      ctx.save();
      ctx.translate(s.x, s.y);
      ctx.rotate(s.angle);
      ctx.strokeStyle = s.color;
      ctx.globalAlpha = alpha;
      ctx.lineWidth = 4;
      ctx.beginPath();
      ctx.arc(0, 0, s.radius * 0.72, -0.75, 0.75);
      ctx.stroke();
      ctx.restore();
    }

    // Projectiles
    for (const p of data.projectiles) {
      ctx.fillStyle = p.color;
      ctx.beginPath();
      ctx.arc(p.x, p.y, 2.8, 0, Math.PI * 2);
      ctx.fill();
    }

    // Particles & floating texts
    for (const p of data.particles.particles) {
      ctx.globalAlpha = Math.max(0, Math.min(1, p.life / p.maxLife));
      ctx.fillStyle = p.color;
      ctx.fillRect(p.x - p.size * 0.5, p.y - p.size * 0.5, p.size, p.size);
    }
    ctx.globalAlpha = 1;

    for (const t of data.particles.texts) {
      ctx.globalAlpha = Math.max(0, Math.min(1, t.life / t.maxLife));
      ctx.font = t.bold ? 'bold 13px Consolas, monospace' : 'bold 11px Consolas, monospace';
      ctx.textAlign = 'center';
      ctx.fillStyle = '#000000';
      ctx.fillText(t.text, t.x + 1, t.y + 1);
      ctx.fillStyle = t.color;
      ctx.fillText(t.text, t.x, t.y);
    }
    ctx.globalAlpha = 1;

    // Warm underground lantern glow vignette around player
    if (player.y > (SURFACE_Y + 0.4) * TILE_SIZE) {
      const grad = ctx.createRadialGradient(
        player.x,
        player.y - 14,
        24,
        player.x,
        player.y - 14,
        235,
      );
      grad.addColorStop(0, 'rgba(251, 191, 36, 0.08)');
      grad.addColorStop(1, 'rgba(5, 7, 12, 0.36)');
      ctx.fillStyle = grad;
      ctx.fillRect(camX, camY, w, h);
    }

    ctx.restore();

    // Screen-space underground radar / extraction edge pings
    this.drawRadarPings(ctx, w, h, camX, camY, data);
  }

  private drawSky(
    ctx: CanvasRenderingContext2D,
    w: number,
    h: number,
    dayTime: number,
    camX: number,
    camY: number,
    elapsed: number,
  ): void {
    const surfaceScreenY = SURFACE_Y * TILE_SIZE - camY;
    const isNight = dayTime >= 0.65;
    const isDusk = dayTime >= 0.52 && dayTime < 0.65;

    const grad = ctx.createLinearGradient(0, 0, 0, Math.max(200, surfaceScreenY + 80));
    if (isNight) {
      grad.addColorStop(0, '#070913');
      grad.addColorStop(1, '#1e1124');
    } else if (isDusk) {
      grad.addColorStop(0, '#1e293b');
      grad.addColorStop(0.6, '#7c2d12');
      grad.addColorStop(1, '#ea580c');
    } else {
      grad.addColorStop(0, '#1e3a5f');
      grad.addColorStop(0.65, '#475569');
      grad.addColorStop(1, '#94a3b8');
    }

    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, w, h);

    // Stars at night
    if (isNight || isDusk) {
      ctx.fillStyle = isNight ? 'rgba(255,255,255,0.75)' : 'rgba(255,255,255,0.28)';
      for (let i = 0; i < 45; i++) {
        const sx = ((i * 197 + 41) % w);
        const sy = ((i * 89 + 23) % Math.max(120, Math.min(h, surfaceScreenY)));
        const twinkle = (Math.sin(elapsed * 2 + i) + 1) * 0.5;
        ctx.fillRect(sx, sy, twinkle > 0.5 ? 2 : 1, twinkle > 0.5 ? 2 : 1);
      }
    }

    // Sun or Blood Moon
    if (surfaceScreenY > 10) {
      const celestialX = isNight
        ? ((dayTime - 0.65) / 0.35) * w
        : (dayTime / 0.65) * w;
      const arc = Math.sin((isNight ? (dayTime - 0.65) / 0.35 : dayTime / 0.65) * Math.PI);
      const celestialY = Math.max(40, surfaceScreenY - 90 - arc * 110);

      ctx.beginPath();
      ctx.arc(celestialX, celestialY, isNight ? 20 : 24, 0, Math.PI * 2);
      ctx.fillStyle = isNight ? '#ef4444' : isDusk ? '#fb923c' : '#fde047';
      ctx.fill();
    }

    // Parallax ruined skyline silhouette
    if (surfaceScreenY > 0) {
      ctx.fillStyle = isNight ? '#0c101b' : '#243040';
      for (let i = 0; i < 24; i++) {
        const bx = i * 110 - (camX * 0.25) % 110;
        const bh = 38 + ((i * 53) % 75);
        ctx.fillRect(bx, surfaceScreenY - bh, 78, bh + 12);
        // Broken top notches
        ctx.fillRect(bx + 12, surfaceScreenY - bh - 12, 24, 14);
      }
    }
  }

  private drawLandmarks(
    ctx: CanvasRenderingContext2D,
    world: World,
    extractionActive: boolean,
    elapsed: number,
  ): void {
    const sy = SURFACE_Y * TILE_SIZE;
    for (const lm of world.landmarks) {
      const lx = lm.tx * TILE_SIZE;
      if (lm.kind === 'house') {
        ctx.fillStyle = '#334155';
        ctx.fillRect(lx, sy - 64, lm.widthTiles * TILE_SIZE, 64);
        ctx.fillStyle = '#1e293b';
        ctx.beginPath();
        ctx.moveTo(lx - 8, sy - 64);
        ctx.lineTo(lx + (lm.widthTiles * TILE_SIZE) / 2, sy - 98);
        ctx.lineTo(lx + lm.widthTiles * TILE_SIZE + 8, sy - 64);
        ctx.closePath();
        ctx.fill();
        // Boarded windows
        ctx.fillStyle = '#78350f';
        ctx.fillRect(lx + 18, sy - 44, 24, 20);
        ctx.fillRect(lx + 96, sy - 44, 24, 20);
      } else if (lm.kind === 'car') {
        ctx.fillStyle = '#475569';
        ctx.fillRect(lx + 6, sy - 22, 68, 16);
        ctx.fillRect(lx + 18, sy - 34, 38, 14);
        ctx.fillStyle = '#0f172a';
        ctx.beginPath();
        ctx.arc(lx + 20, sy - 6, 7, 0, Math.PI * 2);
        ctx.arc(lx + 60, sy - 6, 7, 0, Math.PI * 2);
        ctx.fill();
      } else if (lm.kind === 'tree') {
        ctx.fillStyle = '#451a03';
        ctx.fillRect(lx + 18, sy - 54, 10, 54);
        ctx.fillStyle = '#14532d';
        ctx.beginPath();
        ctx.arc(lx + 23, sy - 60, 22, 0, Math.PI * 2);
        ctx.fill();
      } else if (lm.kind === 'lamp') {
        ctx.fillStyle = '#64748b';
        ctx.fillRect(lx + 12, sy - 68, 4, 68);
        ctx.fillRect(lx + 12, sy - 68, 14, 4);
        ctx.fillStyle = 'rgba(253, 224, 71, 0.7)';
        ctx.fillRect(lx + 20, sy - 64, 6, 5);
      } else if (lm.kind === 'helipad') {
        ctx.fillStyle = '#334155';
        ctx.fillRect(lx, sy - 7, lm.widthTiles * TILE_SIZE, 7);
        ctx.fillStyle = extractionActive ? '#22c55e' : '#eab308';
        ctx.font = 'bold 12px Consolas, monospace';
        ctx.textAlign = 'center';
        ctx.fillText('H  EXTRACT', lx + (lm.widthTiles * TILE_SIZE) / 2, sy - 11);
        if (extractionActive) {
          const pulse = 0.35 + Math.sin(elapsed * 6) * 0.2;
          ctx.fillStyle = `rgba(34, 197, 94, ${pulse})`;
          ctx.fillRect(lx + 6, sy - 140, lm.widthTiles * TILE_SIZE - 12, 134);
        }
      }
    }
  }

  private drawTile(
    ctx: CanvasRenderingContext2D,
    world: World,
    tx: number,
    ty: number,
    dayTime: number,
  ): void {
    const type = world.getTile(tx, ty);
    if (type === TileType.SKY) return;

    const px = tx * TILE_SIZE;
    const py = ty * TILE_SIZE;
    const light = world.light[ty][tx];

    if (light === 0) {
      ctx.fillStyle = '#05070b';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
      return;
    }

    if (type === TileType.TUNNEL) {
      ctx.fillStyle = '#1b1410';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
      // Subtle climbable wooden foothold rungs inside dug shafts
      ctx.fillStyle = 'rgba(120, 83, 52, 0.36)';
      ctx.fillRect(px + 9, py + 6, 14, 3);
      ctx.fillRect(px + 9, py + 20, 14, 3);
      ctx.fillRect(px + 7, py, 2, TILE_SIZE);
      ctx.fillRect(px + 23, py, 2, TILE_SIZE);
    } else if (type === TileType.GRASS) {
      ctx.fillStyle = '#5c3d28';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
      ctx.fillStyle = dayTime >= 0.65 ? '#1f4a2a' : '#2e7d32';
      ctx.fillRect(px, py, TILE_SIZE, 8);
      ctx.fillStyle = '#4ade80';
      ctx.fillRect(px + 4, py, 3, 4);
      ctx.fillRect(px + 18, py, 4, 5);
    } else if (type === TileType.DIRT) {
      ctx.fillStyle = '#6b442a';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
      ctx.fillStyle = '#52321e';
      ctx.fillRect(px + 5, py + 7, 5, 4);
      ctx.fillRect(px + 19, py + 19, 6, 5);
    } else if (type === TileType.CLAY) {
      ctx.fillStyle = '#7c4a3a';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
      ctx.fillStyle = '#5c3328';
      ctx.fillRect(px + 4, py + 12, 9, 4);
      ctx.fillRect(px + 17, py + 5, 7, 5);
    } else if (type === TileType.ROCK) {
      ctx.fillStyle = '#4b5563';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
      ctx.fillStyle = '#374151';
      ctx.fillRect(px + 3, py + 4, 12, 10);
      ctx.fillRect(px + 17, py + 16, 11, 11);
    } else if (type === TileType.BUNKER_WALL) {
      ctx.fillStyle = '#334155';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
      ctx.strokeStyle = '#1e293b';
      ctx.lineWidth = 2;
      ctx.strokeRect(px + 2, py + 2, TILE_SIZE - 4, TILE_SIZE - 4);
    } else if (type === TileType.BEDROCK) {
      ctx.fillStyle = '#1f2937';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
      ctx.fillStyle = '#111827';
      ctx.fillRect(px + 4, py + 4, 8, 8);
      ctx.fillRect(px + 18, py + 18, 9, 9);
    } else if (type === TileType.HATCH_CLOSED || type === TileType.HATCH_OPEN) {
      ctx.fillStyle = '#1b1410';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
      if (type === TileType.HATCH_CLOSED) {
        ctx.fillStyle = '#92400e';
        ctx.fillRect(px + 1, py + 2, TILE_SIZE - 2, 10);
        ctx.fillStyle = '#b45309';
        ctx.fillRect(px + 5, py + 4, TILE_SIZE - 10, 4);
        // Hatch HP bar if damaged
        const hp = world.tileHp[ty][tx];
        const max = world.maxHp[ty][tx];
        if (hp < max) {
          ctx.fillStyle = '#ef4444';
          ctx.fillRect(px + 2, py - 4, ((TILE_SIZE - 4) * hp) / max, 3);
        }
      } else {
        ctx.fillStyle = '#92400e';
        ctx.fillRect(px + 2, py + 2, 6, 14);
      }
    }

    // Digging damage cracks
    if (world.isDiggable(tx, ty)) {
      const hp = world.tileHp[ty][tx];
      const max = world.maxHp[ty][tx];
      if (hp < max) {
        const pct = 1 - hp / max;
        ctx.strokeStyle = `rgba(10, 10, 10, ${0.4 + pct * 0.5})`;
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.moveTo(px + 6, py + 6);
        ctx.lineTo(px + 16, py + 15);
        if (pct > 0.35) ctx.lineTo(px + 26, py + 10);
        if (pct > 0.65) {
          ctx.moveTo(px + 16, py + 15);
          ctx.lineTo(px + 10, py + 27);
        }
        ctx.stroke();
      }
    }

    // Dim explored but currently unlit tiles
    if (light === 1) {
      ctx.fillStyle = 'rgba(5, 8, 14, 0.56)';
      ctx.fillRect(px, py, TILE_SIZE, TILE_SIZE);
    }
  }

  private drawLoot(
    ctx: CanvasRenderingContext2D,
    loot: LootSpot,
    world: World,
    elapsed: number,
  ): void {
    if (loot.opened) return;
    const tx = Math.floor(loot.x / TILE_SIZE);
    const ty = Math.floor((loot.y - 6) / TILE_SIZE);
    if (ty > SURFACE_Y && (world.light[ty]?.[tx] ?? 0) === 0) return;

    const drawY = loot.parachuteY !== undefined ? loot.parachuteY : loot.y;

    if (loot.parachuteY !== undefined) {
      // Parachute canopy
      ctx.fillStyle = '#f97316';
      ctx.beginPath();
      ctx.arc(loot.x, drawY - 30, 14, Math.PI, 0);
      ctx.fill();
      ctx.strokeStyle = '#e5e7eb';
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(loot.x - 12, drawY - 30);
      ctx.lineTo(loot.x - 6, drawY - 14);
      ctx.moveTo(loot.x + 12, drawY - 30);
      ctx.lineTo(loot.x + 6, drawY - 14);
      ctx.stroke();
    }

    const glow = 0.55 + Math.sin(elapsed * 4) * 0.25;
    if (loot.kind === 'buried_cache') {
      ctx.fillStyle = `rgba(250, 204, 21, ${glow * 0.3})`;
      ctx.beginPath();
      ctx.arc(loot.x, drawY - 10, 18, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = '#b45309';
      ctx.fillRect(loot.x - 11, drawY - 16, 22, 16);
      ctx.fillStyle = '#fbbf24';
      ctx.fillRect(loot.x - 11, drawY - 11, 22, 3);
      ctx.fillRect(loot.x - 2, drawY - 13, 4, 6);
    } else if (loot.kind === 'airdrop') {
      ctx.fillStyle = '#0ea5e9';
      ctx.fillRect(loot.x - 12, drawY - 20, 24, 20);
      ctx.fillStyle = '#facc15';
      ctx.fillRect(loot.x - 12, drawY - 12, 24, 4);
    } else {
      ctx.fillStyle = '#92400e';
      ctx.fillRect(loot.x - 11, drawY - 18, 22, 18);
      ctx.strokeStyle = '#d97706';
      ctx.lineWidth = 2;
      ctx.strokeRect(loot.x - 11, drawY - 18, 22, 18);
    }
  }

  private drawPlayer(ctx: CanvasRenderingContext2D, p: Player, elapsed: number): void {
    ctx.save();
    if (p.invulnTimer > 0 && Math.floor(elapsed * 20) % 2 === 0) {
      ctx.globalAlpha = 0.5;
    }
    const legOff = Math.sin(p.walkAnim) * 3;
    const x = p.x;
    const y = p.y;

    // Legs
    ctx.fillStyle = '#1e3a8a';
    ctx.fillRect(x - 6, y - 10 + legOff * 0.4, 5, 10);
    ctx.fillRect(x + 1, y - 10 - legOff * 0.4, 5, 10);

    // Jacket (Amber survivor hoodie)
    ctx.fillStyle = '#d97706';
    ctx.fillRect(x - 7, y - 21, 14, 12);

    // Head + Headlamp
    ctx.fillStyle = '#fed7aa';
    ctx.fillRect(x - 5, y - 29, 10, 9);
    ctx.fillStyle = '#451a03';
    ctx.fillRect(x - 6, y - 31, 12, 4);
    // Headlamp beam dot
    ctx.fillStyle = '#fef08a';
    ctx.fillRect(p.facing > 0 ? x + 3 : x - 6, y - 29, 3, 3);

    // Held weapon
    const wep = WEAPONS[p.activeWeapon];
    ctx.fillStyle = wep.color;
    const swing = p.swingAnim > 0 ? Math.sin((p.swingAnim / 0.16) * Math.PI) * 14 : 0;
    const wx = x + p.facing * (7 + swing * 0.35);
    const wy = y - 16 - swing * 0.25;
    if (wep.category === 'ranged') {
      ctx.fillRect(p.facing > 0 ? wx : wx - 12, wy, 12, 4);
    } else {
      ctx.fillRect(p.facing > 0 ? wx : wx - 4, wy - 8, 4, 14);
    }
    ctx.restore();
  }

  private drawCompanion(ctx: CanvasRenderingContext2D, c: Companion, elapsed: number): void {
    const x = c.x;
    const y = c.y;

    if (!c.rescued) {
      // Beacon ring around trapped family/friend
      const pulse = 14 + Math.sin(elapsed * 4) * 4;
      ctx.strokeStyle = 'rgba(56, 189, 248, 0.75)';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(x, y - 14, pulse, 0, Math.PI * 2);
      ctx.stroke();
    }

    if (c.downed) {
      ctx.fillStyle = c.profile.shirtColor;
      ctx.fillRect(x - 12, y - 8, 24, 8);
      ctx.fillStyle = '#ef4444';
      ctx.font = 'bold 10px Consolas, monospace';
      ctx.textAlign = 'center';
      ctx.fillText(`HELP ${c.name.toUpperCase()} [E]`, x, y - 16);
      return;
    }

    const legOff = Math.sin(c.walkAnim) * 2.5;
    ctx.fillStyle = '#1f2937';
    ctx.fillRect(x - 6, y - 10 + legOff * 0.4, 5, 10);
    ctx.fillRect(x + 1, y - 10 - legOff * 0.4, 5, 10);

    ctx.fillStyle = c.profile.shirtColor;
    ctx.fillRect(x - 7, y - 21, 14, 12);

    ctx.fillStyle = '#fed7aa';
    ctx.fillRect(x - 5, y - 29, 10, 9);
    ctx.fillStyle = c.profile.hairColor;
    ctx.fillRect(x - 6, y - 31, 12, 4);

    // Weapon visual
    const wep = WEAPONS[c.weapon];
    ctx.fillStyle = wep.color;
    ctx.fillRect(c.facing > 0 ? x + 6 : x - 14, y - 16, 10, 3);

    // Nameplate & mini HP bar
    ctx.font = 'bold 10px Consolas, monospace';
    ctx.textAlign = 'center';
    ctx.fillStyle = '#e0f2fe';
    ctx.fillText(c.name.toUpperCase(), x, y - 38);

    if (c.rescued) {
      ctx.fillStyle = 'rgba(0,0,0,0.6)';
      ctx.fillRect(x - 14, y - 36, 28, 3);
      ctx.fillStyle = '#22c55e';
      ctx.fillRect(x - 14, y - 36, (28 * c.hp) / c.maxHp, 3);
    }
  }

  private drawZombie(ctx: CanvasRenderingContext2D, z: Zombie, isNight: boolean): void {
    const x = z.x;
    const y = z.y;
    const flash = z.hitFlash > 0;
    const legOff = Math.sin(z.walkAnim) * 3;

    const skin = flash
      ? '#ffffff'
      : z.type === 'runner'
        ? '#84cc16'
        : z.type === 'brute'
          ? '#4d7c0f'
          : z.type === 'crawler'
            ? '#65a30d'
            : '#4ade80';

    const coat = flash
      ? '#ffffff'
      : z.type === 'brute'
        ? '#3f3f46'
        : z.type === 'runner'
          ? '#7f1d1d'
          : '#374151';

    if (z.type === 'crawler') {
      ctx.fillStyle = coat;
      ctx.fillRect(x - 10, y - 12, 20, 10);
      ctx.fillStyle = skin;
      ctx.fillRect(z.facing > 0 ? x + 4 : x - 11, y - 16, 8, 8);
    } else {
      const halfW = z.width * 0.42;
      ctx.fillStyle = '#1f2937';
      ctx.fillRect(x - halfW, y - 10 + legOff * 0.4, 5, 10);
      ctx.fillRect(x + halfW - 5, y - 10 - legOff * 0.4, 5, 10);

      ctx.fillStyle = coat;
      ctx.fillRect(x - halfW, y - z.height + 8, halfW * 2, z.height - 16);

      ctx.fillStyle = skin;
      ctx.fillRect(x - 5, y - z.height, 10, 9);

      // Outstretched zombie arms
      ctx.fillStyle = skin;
      ctx.fillRect(z.facing > 0 ? x + 4 : x - 13, y - z.height + 11, 9, 4);
    }

    // Glowing eyes at night
    ctx.fillStyle = isNight ? '#ef4444' : '#dc2626';
    ctx.fillRect(z.facing > 0 ? x + 2 : x - 4, y - z.height + 3, 2, 2);

    if (z.hp < z.maxHp) {
      ctx.fillStyle = 'rgba(0,0,0,0.6)';
      ctx.fillRect(x - 12, y - z.height - 6, 24, 3);
      ctx.fillStyle = '#ef4444';
      ctx.fillRect(x - 12, y - z.height - 6, (24 * z.hp) / z.maxHp, 3);
    }
  }

  private drawChopper(ctx: CanvasRenderingContext2D, x: number, y: number, elapsed: number): void {
    const bob = Math.sin(elapsed * 3) * 4;
    const cy = y + bob;
    ctx.fillStyle = '#166534';
    ctx.fillRect(x - 28, cy, 56, 22);
    ctx.fillRect(x - 50, cy + 5, 24, 7);
    ctx.fillStyle = '#38bdf8';
    ctx.fillRect(x + 8, cy + 4, 16, 10);
    // Rotor spin
    const bladeW = 14 + Math.abs(Math.sin(elapsed * 28)) * 48;
    ctx.fillStyle = '#e5e7eb';
    ctx.fillRect(x - bladeW, cy - 8, bladeW * 2, 3);
    ctx.fillRect(x - 2, cy - 8, 4, 8);
    // Skids
    ctx.fillStyle = '#9ca3af';
    ctx.fillRect(x - 22, cy + 25, 44, 3);
  }

  private drawRadarPings(
    ctx: CanvasRenderingContext2D,
    w: number,
    h: number,
    camX: number,
    camY: number,
    data: RenderContextData,
  ): void {
    const targets: Array<{ x: number; y: number; label: string; color: string; maxDist: number }> = [];

    for (const c of data.companions) {
      if (!c.rescued) {
        targets.push({
          x: c.x,
          y: c.y - 16,
          label: `SOS ${c.name}`,
          color: '#38bdf8',
          maxDist: 18 * TILE_SIZE,
        });
      }
    }

    for (const loot of data.world.lootSpots) {
      if (!loot.opened && loot.kind === 'buried_cache') {
        targets.push({
          x: loot.x,
          y: loot.y - 10,
          label: 'CACHE',
          color: '#fbbf24',
          maxDist: 14 * TILE_SIZE,
        });
      }
    }

    if (data.extractionActive) {
      targets.push({
        x: (data.world.helipadTx + 0.5) * TILE_SIZE,
        y: (SURFACE_Y - 1) * TILE_SIZE,
        label: 'EXTRACT',
        color: '#22c55e',
        maxDist: Infinity,
      });
    }

    for (const t of targets) {
      const dist = Math.hypot(t.x - data.player.x, t.y - data.player.y);
      if (dist > t.maxDist) continue;
      const sx = t.x - camX;
      const sy = t.y - camY;
      const onScreen = sx > 24 && sx < w - 24 && sy > 50 && sy < h - 50;
      if (onScreen && t.label !== 'EXTRACT') continue;

      const clampedX = Math.max(48, Math.min(w - 48, sx));
      const clampedY = Math.max(76, Math.min(h - 90, sy));
      ctx.save();
      ctx.fillStyle = 'rgba(15, 23, 42, 0.85)';
      ctx.strokeStyle = t.color;
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.roundRect(clampedX - 38, clampedY - 11, 76, 22, 11);
      ctx.fill();
      ctx.stroke();
      ctx.fillStyle = t.color;
      ctx.font = 'bold 10px Consolas, monospace';
      ctx.textAlign = 'center';
      ctx.fillText(`${t.label} ${Math.round(dist / TILE_SIZE)}m`, clampedX, clampedY + 3);
      ctx.restore();
    }
  }
}
