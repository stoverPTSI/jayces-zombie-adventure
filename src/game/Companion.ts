import { CompanionId, Projectile, SquadOrder, TILE_SIZE, WeaponId } from './types';
import { WEAPONS } from './Weapons';
import { World } from './World';
import { Player } from './Player';
import { ParticleSystem } from './Particles';
import { AudioSFX } from './Audio';
import type { Zombie } from './Zombie';

export interface CompanionProfile {
  id: CompanionId;
  name: string;
  role: string;
  maxHp: number;
  startWeapon: WeaponId;
  meleeMult: number;
  rangedMult: number;
  shirtColor: string;
  hairColor: string;
  rescueLine: string;
}

export const COMPANION_PROFILES: Record<CompanionId, CompanionProfile> = {
  shane: {
    id: 'shane',
    name: 'Shane',
    role: 'Brother · Brawler',
    maxHp: 115,
    startWeapon: 'axe',
    meleeMult: 1.3,
    rangedMult: 1.0,
    shirtColor: '#2563eb',
    hairColor: '#78350f',
    rescueLine: "Jayce! Thought I'd never find you!",
  },
  dad: {
    id: 'dad',
    name: 'Dad',
    role: 'Marksman · Protector',
    maxHp: 135,
    startWeapon: 'pistol',
    meleeMult: 1.0,
    rangedMult: 1.25,
    shirtColor: '#475569',
    hairColor: '#cbd5e1',
    rescueLine: "Stay sharp, Jayce—I've got your back!",
  },
  jim: {
    id: 'jim',
    name: 'Jim',
    role: 'Veteran · Medic',
    maxHp: 120,
    startWeapon: 'shotgun',
    meleeMult: 1.05,
    rangedMult: 1.1,
    shirtColor: '#15803d',
    hairColor: '#92400e',
    rescueLine: "Good timing, kid! Let's clear 'em out!",
  },
};

export class Companion {
  readonly profile: CompanionProfile;
  x: number;
  y: number;
  vx = 0;
  vy = 0;
  readonly width = 18;
  readonly height = 27;
  facing = 1;

  rescued = false;
  downed = false;
  downedTimer = 35;

  hp: number;
  maxHp: number;
  weapon: WeaponId;
  attackTimer = 0;
  medicTimer = 7;
  swingAnim = 0;
  walkAnim = 0;
  holdX: number;
  holdY: number;

  constructor(id: CompanionId, tx: number, ty: number) {
    this.profile = COMPANION_PROFILES[id];
    this.x = (tx + 0.5) * TILE_SIZE;
    this.y = (ty + 1) * TILE_SIZE;
    this.holdX = this.x;
    this.holdY = this.y;
    this.hp = this.profile.maxHp;
    this.maxHp = this.profile.maxHp;
    this.weapon = this.profile.startWeapon;
  }

  get id(): CompanionId {
    return this.profile.id;
  }

  get name(): string {
    return this.profile.name;
  }

  upgradeWeaponIfBetter(candidate: WeaponId): boolean {
    if (WEAPONS[candidate].tier > WEAPONS[this.weapon].tier) {
      this.weapon = candidate;
      return true;
    }
    return false;
  }

  rescue(player: Player): void {
    this.rescued = true;
    this.downed = false;
    this.hp = this.maxHp;
    this.holdX = player.x;
    this.holdY = player.y;
  }

  revive(fullMedkit: boolean): void {
    this.downed = false;
    this.downedTimer = 35;
    this.hp = Math.round(this.maxHp * (fullMedkit ? 0.9 : 0.55));
  }

  takeDamage(amount: number, particles: ParticleSystem): void {
    if (!this.rescued || this.downed) return;
    this.hp -= amount;
    particles.spawnBlood(this.x, this.y - 14, 4);
    if (this.hp <= 0) {
      this.hp = 0;
      this.downed = true;
      this.downedTimer = 35;
      particles.spawnText(this.x, this.y - 32, `${this.name} DOWN! [E] Revive`, '#fca5a5', 1.8, true);
    }
  }

  update(
    dt: number,
    player: Player,
    allies: Companion[],
    zombies: Zombie[],
    world: World,
    order: SquadOrder,
    projectiles: Projectile[],
    particles: ParticleSystem,
    onKillCredit?: () => void,
  ): void {
    if (!this.rescued) return;

    this.attackTimer = Math.max(0, this.attackTimer - dt);
    this.swingAnim = Math.max(0, this.swingAnim - dt);

    if (this.downed) {
      this.downedTimer -= dt;
      if (this.downedTimer <= 0) {
        // Auto-recover weakly if bleed-out timer expires so companions aren't permanently soft-deleted from family squad, with penalty
        this.hp = Math.round(this.maxHp * 0.25);
        this.downed = false;
        this.downedTimer = 35;
        particles.spawnText(this.x, this.y - 28, `${this.name} recovered!`, '#fde68a', 1.3);
      }
      return;
    }

    // Jim's Medic aura
    if (this.id === 'jim') {
      this.medicTimer -= dt;
      if (this.medicTimer <= 0) {
        this.medicTimer = 7.0;
        if (Math.hypot(player.x - this.x, player.y - this.y) < 160 && player.hp < player.maxHp) {
          player.hp = Math.min(player.maxHp, player.hp + 5);
          particles.spawnText(player.x, player.y - 32, '+5 HP (Jim)', '#4ade80', 0.9);
        }
        for (const ally of allies) {
          if (ally.rescued && !ally.downed && ally.hp < ally.maxHp) {
            if (Math.hypot(ally.x - this.x, ally.y - this.y) < 160) {
              ally.hp = Math.min(ally.maxHp, ally.hp + 5);
            }
          }
        }
      }
    }

    // Find nearest zombie in aggro range
    const def = WEAPONS[this.weapon];
    const aggroRange = def.category === 'ranged' ? Math.max(def.range, 360) : 230;
    let nearest: Zombie | null = null;
    let nearestDist = Infinity;

    for (const z of zombies) {
      const d = Math.hypot(z.x - this.x, z.y - this.y);
      if (d < aggroRange && d < nearestDist && this.hasLineOfSight(z, world, def.category === 'ranged')) {
        nearest = z;
        nearestDist = d;
      }
    }

    // Determine desired position
    const slotOffset = this.id === 'shane' ? -28 : this.id === 'dad' ? 28 : -52;
    let targetX = order === 'follow' ? player.x + slotOffset : this.holdX;
    let targetY = order === 'follow' ? player.y : this.holdY;

    if (nearest && def.category === 'melee') {
      targetX = nearest.x;
      targetY = nearest.y;
    }

    // Catch up cleanly in FOLLOW mode if separated by > 18 tiles
    const distToPlayer = Math.hypot(player.x - this.x, player.y - this.y);
    if (order === 'follow' && distToPlayer > 18 * TILE_SIZE) {
      this.x = player.x + (slotOffset > 0 ? 16 : -16);
      this.y = player.y;
      this.vx = 0;
      this.vy = 0;
    }

    // Movement toward target
    const dx = targetX - this.x;
    const dy = targetY - this.y;
    const speed = 152;
    this.vx = Math.abs(dx) > 10 ? Math.sign(dx) * speed : 0;

    const tx = Math.floor(this.x / TILE_SIZE);
    const bodyTy = Math.floor((this.y - 12) / TILE_SIZE);
    const inTunnel = world.isClimbable(tx, bodyTy);

    if (inTunnel) {
      if (Math.abs(dy) > 8) {
        this.vy = Math.sign(dy) * 140;
      } else {
        this.vy = 0;
      }
    } else {
      this.vy = Math.min(500, this.vy + 820 * dt);
      if (dy < -24 && Math.abs(this.vy) < 5) {
        this.vy = -290;
      }
    }

    this.moveAndCollide(dt, world);

    if (nearest) {
      this.facing = nearest.x >= this.x ? 1 : -1;
    } else if (Math.abs(this.vx) > 5) {
      this.facing = this.vx > 0 ? 1 : -1;
    }

    if (Math.abs(this.vx) > 8 || (inTunnel && Math.abs(this.vy) > 8)) {
      this.walkAnim += dt * 9;
    }

    // Combat
    if (nearest && this.attackTimer <= 0) {
      const aimX = nearest.x - this.x;
      const aimY = (nearest.y - 14) - (this.y - 14);
      const dist = Math.hypot(aimX, aimY);

      if (def.category === 'melee' && dist <= def.range + 14) {
        const dmg = Math.round(def.damage * this.profile.meleeMult);
        const angle = Math.atan2(aimY, aimX);
        this.attackTimer = def.cooldown * (this.id === 'shane' ? 0.85 : 1.0);
        this.swingAnim = 0.16;
        particles.spawnSlash(this.x, this.y - 14, angle, def.range, def.color);
        AudioSFX.playMelee();

        let hits = 0;
        const maxHits = def.cleaveCount ?? 1;
        for (const z of zombies) {
          if (hits >= maxHits) break;
          const zd = Math.hypot(z.x - this.x, z.y - this.y);
          if (zd <= def.range + 16) {
            const killed = z.takeDamage(dmg, Math.sign(z.x - this.x || this.facing) * def.knockback, particles);
            if (killed && onKillCredit) onKillCredit();
            hits++;
          }
        }
      } else if (def.category === 'ranged' && dist <= def.range) {
        const angle = Math.atan2(aimY, aimX);
        const pellets = def.pellets ?? 1;
        const spread = def.spread ?? 0.04;
        const spd = def.projSpeed ?? 600;
        const dmg = Math.round(def.damage * this.profile.rangedMult);

        this.attackTimer = def.cooldown * 1.15;
        particles.spawnMuzzleFlash(this.x + Math.cos(angle) * 14, this.y - 14 + Math.sin(angle) * 14, angle);
        AudioSFX.playShot(def.id === 'shotgun' ? 'shotgun' : def.id === 'rifle' ? 'rifle' : 'pistol');

        for (let i = 0; i < pellets; i++) {
          const a = angle + (Math.random() - 0.5) * spread;
          projectiles.push({
            x: this.x + Math.cos(a) * 12,
            y: this.y - 14 + Math.sin(a) * 12,
            vx: Math.cos(a) * spd,
            vy: Math.sin(a) * spd,
            damage: dmg,
            knockback: def.knockback,
            life: def.range / spd,
            fromCompanion: true,
            color: '#93c5fd',
          });
        }
      }
    }
  }

  private hasLineOfSight(z: Zombie, world: World, checkWalls: boolean): boolean {
    if (!checkWalls) {
      return Math.abs(z.y - this.y) < 42;
    }
    const steps = Math.max(2, Math.floor(Math.hypot(z.x - this.x, z.y - this.y) / (TILE_SIZE * 0.7)));
    for (let i = 1; i < steps; i++) {
      const t = i / steps;
      const sx = this.x + (z.x - this.x) * t;
      const sy = (this.y - 14) + ((z.y - 14) - (this.y - 14)) * t;
      const tx = Math.floor(sx / TILE_SIZE);
      const ty = Math.floor(sy / TILE_SIZE);
      if (world.isSolidForZombie(tx, ty)) return false;
    }
    return true;
  }

  private moveAndCollide(dt: number, world: World): void {
    const halfW = this.width * 0.5;
    this.x += this.vx * dt;
    const minTy = Math.floor((this.y - this.height + 3) / TILE_SIZE);
    const maxTy = Math.floor((this.y - 3) / TILE_SIZE);

    if (this.vx > 0) {
      const rightTx = Math.floor((this.x + halfW) / TILE_SIZE);
      for (let ty = minTy; ty <= maxTy; ty++) {
        if (!world.isPassableForFriendly(rightTx, ty)) {
          this.x = rightTx * TILE_SIZE - halfW - 0.01;
          this.vx = 0;
          break;
        }
      }
    } else if (this.vx < 0) {
      const leftTx = Math.floor((this.x - halfW) / TILE_SIZE);
      for (let ty = minTy; ty <= maxTy; ty++) {
        if (!world.isPassableForFriendly(leftTx, ty)) {
          this.x = (leftTx + 1) * TILE_SIZE + halfW + 0.01;
          this.vx = 0;
          break;
        }
      }
    }

    this.x = Math.max(TILE_SIZE + halfW, Math.min((world.width - 1) * TILE_SIZE - halfW, this.x));
    this.y += this.vy * dt;

    const minTx = Math.floor((this.x - halfW + 2) / TILE_SIZE);
    const maxTx = Math.floor((this.x + halfW - 2) / TILE_SIZE);

    if (this.vy >= 0) {
      const footTy = Math.floor(this.y / TILE_SIZE);
      for (let tx = minTx; tx <= maxTx; tx++) {
        if (!world.isPassableForFriendly(tx, footTy)) {
          this.y = footTy * TILE_SIZE;
          this.vy = 0;
          break;
        }
      }
    } else {
      const headTy = Math.floor((this.y - this.height) / TILE_SIZE);
      for (let tx = minTx; tx <= maxTx; tx++) {
        if (!world.isPassableForFriendly(tx, headTy)) {
          this.y = (headTy + 1) * TILE_SIZE + this.height;
          this.vy = 0;
          break;
        }
      }
    }
  }
}
