import { AudioSFX } from './Audio';
import { Companion } from './Companion';
import { HUD } from './HUD';
import { ParticleSystem } from './Particles';
import { InputState, Player } from './Player';
import { Renderer } from './Renderer';
import { WEAPONS } from './Weapons';
import { World } from './World';
import { Zombie } from './Zombie';
import {
  GamePhase,
  Projectile,
  RunStats,
  SURFACE_Y,
  SaveData,
  SquadOrder,
  TILE_SIZE,
  TileType,
  ToastMessage,
  WORLD_H,
  WORLD_W,
  WeaponId,
  ZombieType,
} from './types';

const SAVE_KEY = 'jayces_zombie_adventure_save_v1';
const DAY_LENGTH_SEC = 95;

export class Game {
  private readonly renderer: Renderer;
  private readonly hud: HUD;
  private world!: World;
  private player!: Player;
  private companions: Companion[] = [];
  private zombies: Zombie[] = [];
  private projectiles: Projectile[] = [];
  private particles = new ParticleSystem();

  private phase: GamePhase = 'title';
  private day = 1;
  private dayTime = 0.08;
  private endlessMode = false;
  private extractionActive = false;
  private extractionProgress = 0;
  private squadOrder: SquadOrder = 'follow';
  private kills = 0;
  private shakeAmount = 0;
  private elapsed = 0;
  private spawnTimer = 2.0;
  private duskAlerted = false;
  private nightAlerted = false;
  private toasts: ToastMessage[] = [];
  private nextToastId = 1;

  private cameraX = 0;
  private cameraY = 0;
  private mouseClientX = 0;
  private mouseClientY = 0;
  private save: SaveData;

  private input: InputState = {
    left: false,
    right: false,
    up: false,
    down: false,
    jump: false,
    mouseDownLeft: false,
    mouseDownRight: false,
    mouseWorldX: 0,
    mouseWorldY: 0,
  };

  private lastFrame = 0;

  constructor(private readonly canvas: HTMLCanvasElement) {
    this.save = this.loadSave();
    this.renderer = new Renderer(canvas);
    this.hud = new HUD({
      onStartGame: () => this.startNewRun(),
      onResume: () => this.setPhase('playing'),
      onRestart: () => this.startNewRun(),
      onContinueEndless: () => {
        this.endlessMode = true;
        this.extractionActive = false;
        this.extractionProgress = 0;
        this.setPhase('playing');
        this.addToast('ENDLESS MODE! Survive as long as you can!', '#fde047');
      },
      onToggleMute: () => {
        AudioSFX.toggleMute();
      },
      onTogglePause: () => {
        if (this.phase === 'playing') this.setPhase('paused');
        else if (this.phase === 'paused') this.setPhase('playing');
      },
      onSelectSlot: (idx) => {
        this.player.selectSlot(idx);
      },
    });

    this.initWorldState();
    this.bindEvents();
    this.resizeCanvas();
    this.setPhase('title');
    this.lastFrame = performance.now();
    requestAnimationFrame((t) => this.loop(t));
  }

  private initWorldState(): void {
    this.world = new World();
    this.player = new Player(this.world);
    this.companions = this.world.chambers.map(
      (ch) => new Companion(ch.companionId, ch.tx, ch.ty),
    );
    this.zombies = [];
    this.projectiles = [];
    this.particles.clear();

    this.day = 1;
    this.dayTime = 0.08;
    this.endlessMode = false;
    this.extractionActive = false;
    this.extractionProgress = 0;
    this.squadOrder = 'follow';
    this.kills = 0;
    this.shakeAmount = 0;
    this.spawnTimer = 2.0;
    this.duskAlerted = false;
    this.nightAlerted = false;
    this.toasts = [];

    // Seed 5 initial surface patrollers randomly away from starting hatch
    const initialXs: number[] = [];
    for (let i = 0; i < 5; i++) {
      for (let attempt = 0; attempt < 50; attempt++) {
        const tx = 6 + Math.floor(Math.random() * (WORLD_W - 12));
        if (Math.abs(tx - this.world.startTx) < 12) continue;
        if (initialXs.some((x) => Math.abs(x - tx) < 8)) continue;
        initialXs.push(tx);
        this.zombies.push(new Zombie('walker', (tx + 0.5) * TILE_SIZE, SURFACE_Y * TILE_SIZE, 1));
        break;
      }
    }

    this.centerCameraImmediate();
    this.updateLighting();
  }

  private startNewRun(): void {
    AudioSFX.unlock();
    this.initWorldState();
    this.setPhase('playing');
    this.addToast('Start digging! Rescue Shane, Dad & Jim below!', '#fde68a');
  }

  private setPhase(phase: GamePhase): void {
    this.phase = phase;
    const stats: RunStats = {
      daysSurvived: this.day,
      kills: this.kills,
      maxDepthMeters: this.player.maxDepthMeters,
      weaponsUnlocked: this.player.unlockedWeapons.size,
      companionsRescued: this.companions.filter((c) => c.rescued).length,
      extracted: this.endlessMode || phase === 'victory',
    };
    this.hud.renderOverlay(phase, this.save, stats);
    this.pushHudUpdate(true);
  }

  private addToast(text: string, color = '#f9fafb'): void {
    this.toasts.push({ id: this.nextToastId++, text, ttl: 4.0, color });
    if (this.toasts.length > 5) this.toasts.shift();
  }

  private bindEvents(): void {
    window.addEventListener('resize', () => this.resizeCanvas());

    window.addEventListener('keydown', (e) => {
      AudioSFX.unlock();
      const key = e.key.toLowerCase();

      if (key === 'escape') {
        if (this.phase === 'playing') this.setPhase('paused');
        else if (this.phase === 'paused') this.setPhase('playing');
        return;
      }

      if (key === 'm') {
        AudioSFX.toggleMute();
        this.pushHudUpdate(true);
        return;
      }

      if (this.phase !== 'playing') return;

      if (key === 'a' || key === 'arrowleft') this.input.left = true;
      if (key === 'd' || key === 'arrowright') this.input.right = true;
      if (key === 'w' || key === 'arrowup') this.input.up = true;
      if (key === 's' || key === 'arrowdown') this.input.down = true;
      if (key === ' ') {
        this.input.jump = true;
        e.preventDefault();
      }

      if (key >= '1' && key <= '6') {
        this.player.selectSlot(Number(key) - 1);
      } else if (key === 'r') {
        this.player.startReload();
      } else if (key === 'g') {
        if (this.player.useFood()) {
          AudioSFX.playLoot();
          this.particles.spawnText(this.player.x, this.player.y - 34, '+48 Food', '#fbbf24', 1.0);
        }
      } else if (key === 'h') {
        if (this.player.useMedkit()) {
          AudioSFX.playLoot();
          this.particles.spawnText(this.player.x, this.player.y - 34, '+48 HP', '#4ade80', 1.0);
        }
      } else if (key === 'f') {
        this.squadOrder = this.squadOrder === 'follow' ? 'hold' : 'follow';
        for (const c of this.companions) {
          if (c.rescued) {
            c.holdX = c.x;
            c.holdY = c.y;
          }
        }
        this.addToast(
          this.squadOrder === 'follow' ? 'Squad: FOLLOW ME!' : 'Squad: HOLD POSITION!',
          '#38bdf8',
        );
      } else if (key === 'e') {
        this.handleInteract();
      }
    });

    window.addEventListener('keyup', (e) => {
      const key = e.key.toLowerCase();
      if (key === 'a' || key === 'arrowleft') this.input.left = false;
      if (key === 'd' || key === 'arrowright') this.input.right = false;
      if (key === 'w' || key === 'arrowup') this.input.up = false;
      if (key === 's' || key === 'arrowdown') this.input.down = false;
      if (key === ' ') this.input.jump = false;
    });

    this.canvas.addEventListener('mousemove', (e) => {
      this.mouseClientX = e.clientX;
      this.mouseClientY = e.clientY;
    });

    this.canvas.addEventListener('mousedown', (e) => {
      AudioSFX.unlock();
      if (this.phase !== 'playing') return;
      this.mouseClientX = e.clientX;
      this.mouseClientY = e.clientY;
      if (e.button === 0) this.input.mouseDownLeft = true;
      if (e.button === 2) this.input.mouseDownRight = true;
    });

    window.addEventListener('mouseup', (e) => {
      if (e.button === 0) this.input.mouseDownLeft = false;
      if (e.button === 2) this.input.mouseDownRight = false;
    });

    this.canvas.addEventListener('contextmenu', (e) => e.preventDefault());
    this.canvas.addEventListener(
      'wheel',
      (e) => {
        if (this.phase !== 'playing') return;
        this.player.cycleWeapon(e.deltaY > 0 ? 1 : -1);
      },
      { passive: true },
    );
  }

  private resizeCanvas(): void {
    this.canvas.width = window.innerWidth;
    this.canvas.height = window.innerHeight;
  }

  private centerCameraImmediate(): void {
    this.cameraX = this.player.x - this.canvas.width * 0.5;
    this.cameraY = this.player.y - this.canvas.height * 0.5;
    this.clampCamera();
  }

  private clampCamera(): void {
    const maxX = Math.max(0, WORLD_W * TILE_SIZE - this.canvas.width);
    const maxY = Math.max(0, WORLD_H * TILE_SIZE - this.canvas.height);
    this.cameraX = Math.max(0, Math.min(maxX, this.cameraX));
    this.cameraY = Math.max(0, Math.min(maxY, this.cameraY));
  }

  private updateMouseWorld(): void {
    const rect = this.canvas.getBoundingClientRect();
    const scaleX = this.canvas.width / Math.max(1, rect.width);
    const scaleY = this.canvas.height / Math.max(1, rect.height);
    const cx = (this.mouseClientX - rect.left) * scaleX;
    const cy = (this.mouseClientY - rect.top) * scaleY;
    this.input.mouseWorldX = cx + this.cameraX;
    this.input.mouseWorldY = cy + this.cameraY;
  }

  private getHoverTile(): { tx: number; ty: number; inRange: boolean } {
    const tx = Math.floor(this.input.mouseWorldX / TILE_SIZE);
    const ty = Math.floor(this.input.mouseWorldY / TILE_SIZE);
    const tileCx = (tx + 0.5) * TILE_SIZE;
    const tileCy = (ty + 0.5) * TILE_SIZE;
    const dist = Math.hypot(tileCx - this.player.x, tileCy - (this.player.y - 14));
    return { tx, ty, inRange: dist <= TILE_SIZE * 2.65 };
  }

  private loop(now: number): void {
    const dt = Math.min(0.05, (now - this.lastFrame) / 1000);
    this.lastFrame = now;
    this.elapsed += dt;

    if (this.phase === 'playing') {
      this.update(dt);
    }

    this.renderFrame();
    requestAnimationFrame((t) => this.loop(t));
  }

  private update(dt: number): void {
    this.updateMouseWorld();

    // Toast decay
    for (let i = this.toasts.length - 1; i >= 0; i--) {
      this.toasts[i].ttl -= dt;
      if (this.toasts[i].ttl <= 0) this.toasts.splice(i, 1);
    }

    // Day/Night progression
    this.dayTime += dt / DAY_LENGTH_SEC;
    if (this.dayTime >= 0.52 && !this.duskAlerted) {
      this.duskAlerted = true;
      AudioSFX.playAlert();
      this.addToast('Dusk approaching! Get underground or seal hatches!', '#fdba74');
    }
    if (this.dayTime >= 0.65 && !this.nightAlerted) {
      this.nightAlerted = true;
      AudioSFX.playAlert();
      this.addToast('BLOOD NIGHT! Zombie horde surging above!', '#f87171');
    }
    if (this.dayTime >= 1.0) {
      this.dayTime -= 1.0;
      this.day += 1;
      this.duskAlerted = false;
      this.nightAlerted = false;
      this.onNewDay();
    }

    // Parachute airdrop descent
    for (const loot of this.world.lootSpots) {
      if (!loot.opened && loot.parachuteY !== undefined) {
        loot.parachuteY += 42 * dt;
        if (loot.parachuteY >= loot.y) {
          loot.parachuteY = undefined;
        }
      }
    }

    // Player update
    this.player.update(dt, this.input, this.world);
    this.handlePlayerActions(dt);

    // Extraction Helipad check on Day 7+
    if (this.extractionActive) {
      const helipadX = (this.world.helipadTx + 0.5) * TILE_SIZE;
      const helipadY = SURFACE_Y * TILE_SIZE;
      if (Math.random() < 0.35) {
        this.particles.spawnFlareSmoke(helipadX, helipadY - 6);
      }
      const distToPad = Math.hypot(this.player.x - helipadX, this.player.y - helipadY);
      if (distToPad <= 86 && Math.abs(this.player.y - helipadY) < 40) {
        this.extractionProgress += dt;
        if (this.extractionProgress >= 15) {
          this.handleVictory();
          return;
        }
      } else {
        this.extractionProgress = Math.max(0, this.extractionProgress - dt * 0.4);
      }
    }

    // Companions update
    for (const comp of this.companions) {
      comp.update(
        dt,
        this.player,
        this.companions,
        this.zombies,
        this.world,
        this.squadOrder,
        this.projectiles,
        this.particles,
        () => {
          this.kills += 1;
        },
      );
    }

    // Zombie spawns & updates
    this.updateZombieSpawns(dt);
    for (const z of this.zombies) {
      z.update(dt, this.dayTime >= 0.65, this.player, this.companions, this.world, this.particles);
    }

    // Projectiles update
    this.updateProjectiles(dt);

    // Particles
    this.particles.update(dt);
    this.shakeAmount = Math.max(0, this.shakeAmount - dt * 16);

    // Camera smooth follow
    const targetCamX = this.player.x - this.canvas.width * 0.5;
    const targetCamY = this.player.y - this.canvas.height * 0.52;
    this.cameraX += (targetCamX - this.cameraX) * Math.min(1, dt * 8);
    this.cameraY += (targetCamY - this.cameraY) * Math.min(1, dt * 8);
    this.clampCamera();

    this.updateLighting();

    // Player death check
    if (this.player.hp <= 0) {
      this.handleGameOver();
      return;
    }

    this.pushHudUpdate(false);
  }

  private onNewDay(): void {
    this.world.spawnAirdrop(this.day);
    AudioSFX.playLoot();
    this.addToast(`Day ${this.day} Dawn! Supply airdrop spotted on the surface!`, '#38bdf8');

    if (this.day >= 7 && !this.endlessMode && !this.extractionActive) {
      this.extractionActive = true;
      this.extractionProgress = 0;
      AudioSFX.playRescue();
      this.addToast('DAY 7 EXTRACTION! Follow the green EXTRACT beacon to the Helipad!', '#4ade80');
    }
  }

  private handlePlayerActions(dt: number): void {
    const hover = this.getHoverTile();

    // Right-click always quick-digs with best dig tool
    if (this.input.mouseDownRight && hover.inRange && this.world.isDiggable(hover.tx, hover.ty)) {
      this.performDig(hover.tx, hover.ty, dt, this.player.getBestDigPower());
      return;
    }

    if (!this.input.mouseDownLeft) return;

    const wep = this.player.getActiveWeaponDef();
    // If holding shovel or axe and aiming at diggable earth in range -> dig!
    if (wep.digPower >= 1 && hover.inRange && this.world.isDiggable(hover.tx, hover.ty)) {
      this.performDig(hover.tx, hover.ty, dt, wep.digPower);
      return;
    }

    // Otherwise attack!
    if (this.player.attackTimer > 0 || this.player.reloadTimer > 0) return;

    const aimX = this.input.mouseWorldX - this.player.x;
    const aimY = this.input.mouseWorldY - (this.player.y - 14);
    const angle = Math.atan2(aimY, aimX);

    if (wep.category === 'melee') {
      this.player.attackTimer = wep.cooldown;
      this.player.swingAnim = 0.16;
      this.particles.spawnSlash(this.player.x, this.player.y - 14, angle, wep.range, wep.color);
      AudioSFX.playMelee();

      let hits = 0;
      const maxHits = wep.cleaveCount ?? 1;
      for (let i = this.zombies.length - 1; i >= 0; i--) {
        if (hits >= maxHits) break;
        const z = this.zombies[i];
        const dx = z.x - this.player.x;
        const dy = (z.y - 12) - (this.player.y - 14);
        const dist = Math.hypot(dx, dy);
        if (dist <= wep.range + 14) {
          const isCrit = wep.critChance ? Math.random() < wep.critChance : false;
          const dmg = Math.round(wep.damage * (isCrit && wep.critMult ? wep.critMult : 1));
          const killed = z.takeDamage(
            dmg,
            Math.sign(dx || this.player.facing) * wep.knockback,
            this.particles,
            isCrit,
          );
          if (killed) {
            this.zombies.splice(i, 1);
            this.kills += 1;
          }
          hits++;
        }
      }
    } else {
      // Ranged gun
      if (this.player.magazines[wep.id] <= 0) {
        if (this.player.ammo > 0) {
          this.player.startReload();
        } else {
          this.player.attackTimer = 0.35;
          this.particles.spawnText(this.player.x, this.player.y - 34, 'NO AMMO!', '#fca5a5', 0.8);
        }
        return;
      }

      this.player.magazines[wep.id] -= 1;
      this.player.attackTimer = wep.cooldown;
      if (!wep.automatic) {
        this.input.mouseDownLeft = false;
      }

      const pellets = wep.pellets ?? 1;
      const spread = wep.spread ?? 0.04;
      const spd = wep.projSpeed ?? 640;
      this.shakeAmount = wep.id === 'shotgun' ? 5 : 2.5;

      this.particles.spawnMuzzleFlash(
        this.player.x + Math.cos(angle) * 14,
        this.player.y - 14 + Math.sin(angle) * 14,
        angle,
      );
      AudioSFX.playShot(wep.id === 'shotgun' ? 'shotgun' : wep.id === 'rifle' ? 'rifle' : 'pistol');

      for (let i = 0; i < pellets; i++) {
        const a = angle + (Math.random() - 0.5) * spread;
        this.projectiles.push({
          x: this.player.x + Math.cos(a) * 12,
          y: this.player.y - 14 + Math.sin(a) * 12,
          vx: Math.cos(a) * spd,
          vy: Math.sin(a) * spd,
          damage: wep.damage,
          knockback: wep.knockback,
          life: wep.range / spd,
          fromCompanion: false,
          color: '#fef08a',
        });
      }

      if (this.player.magazines[wep.id] === 0 && this.player.ammo > 0) {
        this.player.startReload();
      }
    }
  }

  private performDig(tx: number, ty: number, dt: number, power: number): void {
    const hungryFactor = this.player.hunger < 20 ? 0.72 : 1.0;
    const jimBoost = this.companions.some(
      (c) =>
        c.id === 'jim' &&
        c.rescued &&
        !c.downed &&
        Math.hypot(c.x - this.player.x, c.y - this.player.y) < 140,
    )
      ? 1.25
      : 1.0;

    const digSpeed = 4.6 * power * hungryFactor * jimBoost * dt;
    const { broken, tile } = this.world.damageTile(tx, ty, digSpeed);
    const isRock = tile === TileType.ROCK || tile === TileType.BUNKER_WALL;
    AudioSFX.playDig(isRock);

    if (Math.random() < 0.28) {
      const color =
        tile === TileType.ROCK
          ? '#6b7280'
          : tile === TileType.CLAY
            ? '#9a5b44'
            : '#7c5033';
      this.particles.spawnDirt((tx + 0.5) * TILE_SIZE, (ty + 0.5) * TILE_SIZE, color, 2);
    }

    if (broken) {
      AudioSFX.playBreak();
      this.particles.spawnDirt((tx + 0.5) * TILE_SIZE, (ty + 0.5) * TILE_SIZE, '#854d27', 9);
      // Small chance of finding loose food/scrap while digging deep
      if (Math.random() < 0.045) {
        this.player.wood += 1;
        this.particles.spawnText((tx + 0.5) * TILE_SIZE, ty * TILE_SIZE, '+1 Wood', '#d97706', 0.9);
      }
    }
  }

  private handleInteract(): void {
    // 1. Revive downed companion
    for (const c of this.companions) {
      if (c.rescued && c.downed && Math.hypot(c.x - this.player.x, c.y - this.player.y) < 52) {
        const useMed = this.player.medkits > 0;
        if (useMed) this.player.medkits -= 1;
        c.revive(useMed);
        AudioSFX.playRescue();
        this.particles.spawnText(c.x, c.y - 28, `${c.name} REVIVED!`, '#4ade80', 1.3, true);
        return;
      }
    }

    // 2. Rescue trapped companion (Shane, Dad, Jim)
    for (const c of this.companions) {
      if (!c.rescued && Math.hypot(c.x - this.player.x, c.y - this.player.y) < 58) {
        c.rescue(this.player);
        const ch = this.world.chambers.find((item) => item.companionId === c.id);
        if (ch) ch.rescued = true;
        AudioSFX.playRescue();
        this.particles.spawnText(c.x, c.y - 36, `${c.name} JOINED!`, '#38bdf8', 1.8, true);
        this.addToast(`${c.name}: "${c.profile.rescueLine}"`, '#38bdf8');
        return;
      }
    }

    // 3. Loot nearby crate / airdrop / buried cache
    for (const loot of this.world.lootSpots) {
      if (loot.opened || loot.parachuteY !== undefined) continue;
      if (Math.hypot(loot.x - this.player.x, loot.y - this.player.y) < 54) {
        this.openLoot(loot.id);
        return;
      }
    }

    // 4. Build, toggle, or repair surface hatch
    const ptx = Math.floor(this.player.x / TILE_SIZE);
    for (let dx = -1; dx <= 1; dx++) {
      const tx = ptx + dx;
      const t = this.world.getTile(tx, SURFACE_Y);
      if (t === TileType.HATCH_CLOSED) {
        this.world.setTile(tx, SURFACE_Y, TileType.HATCH_OPEN);
        AudioSFX.playBreak();
        return;
      } else if (t === TileType.HATCH_OPEN) {
        this.world.setTile(tx, SURFACE_Y, TileType.HATCH_CLOSED);
        AudioSFX.playBreak();
        return;
      } else if (t === TileType.TUNNEL && this.player.wood > 0) {
        this.player.wood -= 1;
        this.world.setTile(tx, SURFACE_Y, TileType.HATCH_CLOSED);
        AudioSFX.playLoot();
        this.particles.spawnText((tx + 0.5) * TILE_SIZE, SURFACE_Y * TILE_SIZE - 8, 'Hatch Built!', '#fbbf24', 1.1);
        return;
      }
    }
  }

  private openLoot(id: string): void {
    const loot = this.world.lootSpots.find((l) => l.id === id);
    if (!loot || loot.opened) return;
    loot.opened = true;
    AudioSFX.playLoot();

    if (loot.kind === 'buried_cache' && loot.guaranteedWeapon) {
      const wepId = loot.guaranteedWeapon;
      const def = WEAPONS[wepId];
      const isNew = this.player.unlockWeapon(wepId);
      const ammoBonus = def.category === 'ranged' ? (wepId === 'rifle' ? 30 : wepId === 'shotgun' ? 14 : 20) : 10;
      this.player.ammo += ammoBonus;
      this.player.wood += 1;

      if (isNew) {
        this.addToast(`Found ${def.name}! +${ammoBonus} Ammo`, '#fde047');
        this.particles.spawnText(loot.x, loot.y - 26, `+${def.name}!`, '#fde047', 1.6, true);
      } else {
        this.addToast(`Spare ${def.name} cache (+${ammoBonus} Ammo)`, '#fbbf24');
      }

      // Upgrade any rescued companion with spare weapons!
      this.tryUpgradeCompanionWeapon(wepId);
    } else if (loot.kind === 'airdrop') {
      this.player.food += 2;
      this.player.medkits += 1;
      this.player.ammo += 24;
      this.player.wood += 2;
      this.addToast('Airdrop looted! +2 Food, +1 Medkit, +24 Ammo, +2 Wood', '#38bdf8');
      this.particles.spawnText(loot.x, loot.y - 24, 'AIRDROP!', '#38bdf8', 1.4, true);
    } else {
      this.player.food += 1;
      if (Math.random() < 0.65) this.player.medkits += 1;
      const ammoGain = 10 + Math.floor(Math.random() * 10);
      this.player.ammo += ammoGain;
      this.player.wood += 1 + (Math.random() < 0.5 ? 1 : 0);
      this.particles.spawnText(loot.x, loot.y - 24, `+Food +${ammoGain} Ammo`, '#fbbf24', 1.3);
    }
  }

  private tryUpgradeCompanionWeapon(wepId: WeaponId): void {
    const rescued = this.companions.filter((c) => c.rescued);
    for (const c of rescued) {
      if (c.upgradeWeaponIfBetter(wepId)) {
        this.addToast(`${c.name} equipped ${WEAPONS[wepId].name}!`, '#4ade80');
        return;
      }
    }
  }

  private getInteractPrompt(): string | null {
    for (const c of this.companions) {
      if (c.rescued && c.downed && Math.hypot(c.x - this.player.x, c.y - this.player.y) < 52) {
        return `[E] Revive ${c.name}`;
      }
      if (!c.rescued && Math.hypot(c.x - this.player.x, c.y - this.player.y) < 58) {
        return `[E] Rescue ${c.name} (${c.profile.role})`;
      }
    }
    for (const loot of this.world.lootSpots) {
      if (!loot.opened && loot.parachuteY === undefined && Math.hypot(loot.x - this.player.x, loot.y - this.player.y) < 54) {
        return loot.kind === 'buried_cache' ? `[E] Open Weapon Cache` : `[E] Loot Supply Crate`;
      }
    }
    const ptx = Math.floor(this.player.x / TILE_SIZE);
    if (Math.abs(this.player.y - (SURFACE_Y + 1) * TILE_SIZE) < 56) {
      for (let dx = -1; dx <= 1; dx++) {
        const t = this.world.getTile(ptx + dx, SURFACE_Y);
        if (t === TileType.HATCH_CLOSED) return '[E] Open Surface Hatch';
        if (t === TileType.HATCH_OPEN) return '[E] Close Surface Hatch';
        if (t === TileType.TUNNEL && this.player.wood > 0) return '[E] Build Tunnel Hatch (1 Wood)';
      }
    }
    return null;
  }

  private updateZombieSpawns(dt: number): void {
    const isNight = this.dayTime >= 0.65;
    const cap = Math.min(34, (isNight ? 12 : 6) + this.day * 3 + (this.extractionActive ? 10 : 0));
    if (this.zombies.length >= cap) return;

    this.spawnTimer -= dt;
    if (this.spawnTimer > 0) return;

    this.spawnTimer = this.extractionActive
      ? 1.5
      : isNight
        ? Math.max(1.3, 3.6 - this.day * 0.25)
        : Math.max(3.2, 6.2 - this.day * 0.3);

    // Spawn on surface left or right away from camera center
    const side = Math.random() < 0.5 ? -1 : 1;
    let spawnX = this.player.x + side * (this.canvas.width * 0.55 + 90);
    spawnX = Math.max(2 * TILE_SIZE, Math.min((WORLD_W - 2) * TILE_SIZE, spawnX));

    let type: ZombieType = 'walker';
    const roll = Math.random();
    if (this.day >= 4 && roll < 0.18) type = 'brute';
    else if ((isNight && this.day >= 3) || (this.day >= 5 && roll < 0.42)) type = 'crawler';
    else if ((isNight || this.day >= 2) && roll < 0.6) type = 'runner';

    this.zombies.push(new Zombie(type, spawnX, SURFACE_Y * TILE_SIZE, this.day));
  }

  private updateProjectiles(dt: number): void {
    for (let i = this.projectiles.length - 1; i >= 0; i--) {
      const p = this.projectiles[i];
      p.life -= dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;

      if (p.life <= 0) {
        this.projectiles.splice(i, 1);
        continue;
      }

      const tx = Math.floor(p.x / TILE_SIZE);
      const ty = Math.floor(p.y / TILE_SIZE);
      if (this.world.isSolidForZombie(tx, ty)) {
        this.particles.spawnDirt(p.x, p.y, '#9ca3af', 3);
        this.projectiles.splice(i, 1);
        continue;
      }

      let hit = false;
      for (let zi = this.zombies.length - 1; zi >= 0; zi--) {
        const z = this.zombies[zi];
        if (
          Math.abs(p.x - z.x) < z.width * 0.6 &&
          p.y >= z.y - z.height &&
          p.y <= z.y
        ) {
          const killed = z.takeDamage(
            p.damage,
            Math.sign(p.vx || 1) * p.knockback,
            this.particles,
          );
          if (killed) {
            this.zombies.splice(zi, 1);
            this.kills += 1;
          }
          hit = true;
          break;
        }
      }
      if (hit) {
        this.projectiles.splice(i, 1);
      }
    }
  }

  private updateLighting(): void {
    const sources = [{ x: this.player.x, y: this.player.y - 12, radiusTiles: 6.2 }];
    for (const c of this.companions) {
      if (c.rescued && !c.downed) {
        sources.push({ x: c.x, y: c.y - 12, radiusTiles: 4.5 });
      }
    }
    this.world.updateLighting(sources);
  }

  private handleVictory(): void {
    AudioSFX.playRescue();
    this.save.extractedCount += 1;
    this.updateBestSave();
    this.setPhase('victory');
  }

  private handleGameOver(): void {
    AudioSFX.playAlert();
    this.updateBestSave();
    this.setPhase('gameover');
  }

  private updateBestSave(): void {
    this.save.bestDays = Math.max(this.save.bestDays, this.day);
    this.save.bestKills = Math.max(this.save.bestKills, this.kills);
    this.save.bestDepth = Math.max(this.save.bestDepth, this.player.maxDepthMeters);
    try {
      localStorage.setItem(SAVE_KEY, JSON.stringify(this.save));
    } catch {
      // Ignore storage failures
    }
  }

  private loadSave(): SaveData {
    try {
      const raw = localStorage.getItem(SAVE_KEY);
      if (raw) {
        const parsed = JSON.parse(raw) as Partial<SaveData>;
        return {
          bestDays: parsed.bestDays ?? 0,
          bestKills: parsed.bestKills ?? 0,
          bestDepth: parsed.bestDepth ?? 0,
          extractedCount: parsed.extractedCount ?? 0,
        };
      }
    } catch {
      // Ignore parse failures
    }
    return { bestDays: 0, bestKills: 0, bestDepth: 0, extractedCount: 0 };
  }

  private pushHudUpdate(force: boolean): void {
    this.hud.updateHUD({
      player: this.player,
      companions: this.companions,
      squadOrder: this.squadOrder,
      day: this.day,
      dayTime: this.dayTime,
      endlessMode: this.endlessMode,
      extractionActive: this.extractionActive,
      extractionProgress: this.extractionProgress,
      promptText: this.phase === 'playing' ? this.getInteractPrompt() : null,
      toasts: this.toasts,
      muted: AudioSFX.muted,
      kills: this.kills,
      force,
    });
  }

  private renderFrame(): void {
    this.renderer.render({
      world: this.world,
      player: this.player,
      companions: this.companions,
      zombies: this.zombies,
      projectiles: this.projectiles,
      particles: this.particles,
      cameraX: this.cameraX,
      cameraY: this.cameraY,
      dayTime: this.dayTime,
      day: this.day,
      extractionActive: this.extractionActive,
      extractionProgress: this.extractionProgress,
      hoverTile: this.phase === 'playing' ? this.getHoverTile() : null,
      shakeAmount: this.shakeAmount,
      elapsed: this.elapsed,
    });
  }
}
