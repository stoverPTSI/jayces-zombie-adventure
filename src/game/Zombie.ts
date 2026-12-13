import { SURFACE_Y, TILE_SIZE, TileType, ZombieType } from './types';
import { World } from './World';
import { Player } from './Player';
import { Companion } from './Companion';
import { ParticleSystem } from './Particles';
import { AudioSFX } from './Audio';

export class Zombie {
  readonly type: ZombieType;
  x: number;
  y: number;
  vx = 0;
  vy = 0;
  readonly width: number;
  readonly height: number;
  hp: number;
  maxHp: number;
  speed: number;
  damage: number;
  facing = -1;
  attackCooldown = 0;
  hitFlash = 0;
  walkAnim = Math.random() * 6;
  patrolDir = Math.random() < 0.5 ? -1 : 1;
  patrolTimer = 2 + Math.random() * 3;

  constructor(type: ZombieType, x: number, y: number, dayScale: number) {
    this.type = type;
    this.x = x;
    this.y = y;
    const mult = 1 + (dayScale - 1) * 0.1;

    switch (type) {
      case 'runner':
        this.width = 16;
        this.height = 26;
        this.maxHp = Math.round(35 * mult);
        this.speed = 132;
        this.damage = Math.round(12 * mult);
        break;
      case 'brute':
        this.width = 24;
        this.height = 32;
        this.maxHp = Math.round(130 * mult);
        this.speed = 54;
        this.damage = Math.round(22 * mult);
        break;
      case 'crawler':
        this.width = 18;
        this.height = 20;
        this.maxHp = Math.round(40 * mult);
        this.speed = 98;
        this.damage = Math.round(11 * mult);
        break;
      case 'walker':
      default:
        this.width = 18;
        this.height = 28;
        this.maxHp = Math.round(46 * mult);
        this.speed = 68;
        this.damage = Math.round(10 * mult);
        break;
    }
    this.hp = this.maxHp;
  }

  takeDamage(amount: number, knockbackX: number, particles: ParticleSystem, isCrit = false): boolean {
    this.hp -= amount;
    this.hitFlash = 0.14;
    this.vx = knockbackX * (this.type === 'brute' ? 0.35 : 0.85);
    particles.spawnBlood(this.x, this.y - this.height * 0.5, 6);
    particles.spawnText(
      this.x,
      this.y - this.height - 6,
      isCrit ? `${amount}!` : `${amount}`,
      isCrit ? '#fde047' : '#f87171',
      0.7,
      isCrit,
    );
    AudioSFX.playZombieHit();
    return this.hp <= 0;
  }

  update(
    dt: number,
    isNight: boolean,
    player: Player,
    companions: Companion[],
    world: World,
    particles: ParticleSystem,
  ): void {
    this.attackCooldown = Math.max(0, this.attackCooldown - dt);
    this.hitFlash = Math.max(0, this.hitFlash - dt);

    // Choose target: closest living friendly on surface or reachable shaft
    let target: { x: number; y: number; kind: 'player' | 'companion'; comp?: Companion } | null = null;
    let bestDist = Infinity;

    const consider = (tx: number, ty: number, kind: 'player' | 'companion', comp?: Companion) => {
      const onSurface = ty <= (SURFACE_Y + 0.5) * TILE_SIZE;
      const d = Math.hypot(tx - this.x, ty - this.y);
      const maxDetect = isNight ? 580 : 340;
      if (this.type === 'crawler') {
        if (d < 520 && d < bestDist) {
          bestDist = d;
          target = { x: tx, y: ty, kind, comp };
        }
      } else if ((onSurface || Math.abs(ty - this.y) < 42) && d < maxDetect && d < bestDist) {
        bestDist = d;
        target = { x: tx, y: ty, kind, comp };
      }
    };

    consider(player.x, player.y, 'player');
    for (const c of companions) {
      if (c.rescued && !c.downed) {
        consider(c.x, c.y, 'companion', c);
      }
    }

    let desiredVx = 0;
    if (target) {
      const dx = (target as { x: number }).x - this.x;
      if (Math.abs(dx) > 6) {
        desiredVx = Math.sign(dx) * this.speed * (isNight ? 1.12 : 1.0);
        this.facing = Math.sign(dx);
      }
    } else {
      this.patrolTimer -= dt;
      if (this.patrolTimer <= 0) {
        this.patrolTimer = 2 + Math.random() * 3;
        this.patrolDir *= -1;
      }
      desiredVx = this.patrolDir * this.speed * 0.45;
      this.facing = this.patrolDir;
    }

    // Blend knockback decay with desired velocity
    if (Math.abs(this.vx) > this.speed * 1.25) {
      this.vx *= Math.pow(0.08, dt);
    } else {
      this.vx = desiredVx;
    }

    // Crawlers can climb/drop inside open tunnels
    const tx = Math.floor(this.x / TILE_SIZE);
    const ty = Math.floor((this.y - 6) / TILE_SIZE);
    if (this.type === 'crawler' && world.getTile(tx, ty) === TileType.TUNNEL && target) {
      const dy = (target as { y: number }).y - this.y;
      if (Math.abs(dy) > 10) {
        this.vy = Math.sign(dy) * 88;
      } else {
        this.vy = 0;
      }
    } else {
      this.vy = Math.min(500, this.vy + 820 * dt);
    }

    // Move horizontally & chew hatches if blocked by HATCH_CLOSED
    const halfW = this.width * 0.5;
    this.x += this.vx * dt;
    const minTy = Math.floor((this.y - this.height + 3) / TILE_SIZE);
    const maxTy = Math.floor((this.y - 3) / TILE_SIZE);

    if (this.vx > 0) {
      const rightTx = Math.floor((this.x + halfW) / TILE_SIZE);
      for (let checkTy = minTy; checkTy <= maxTy; checkTy++) {
        if (world.isSolidForZombie(rightTx, checkTy)) {
          this.x = rightTx * TILE_SIZE - halfW - 0.01;
          this.attackHatchIfPresent(rightTx, checkTy, dt, world, particles);
          this.vx = 0;
          break;
        }
      }
    } else if (this.vx < 0) {
      const leftTx = Math.floor((this.x - halfW) / TILE_SIZE);
      for (let checkTy = minTy; checkTy <= maxTy; checkTy++) {
        if (world.isSolidForZombie(leftTx, checkTy)) {
          this.x = (leftTx + 1) * TILE_SIZE + halfW + 0.01;
          this.attackHatchIfPresent(leftTx, checkTy, dt, world, particles);
          this.vx = 0;
          break;
        }
      }
    }

    this.x = Math.max(TILE_SIZE + halfW, Math.min((world.width - 1) * TILE_SIZE - halfW, this.x));

    // Move vertically & chew hatch underneath if night zombie stands on a closed hatch over player!
    this.y += this.vy * dt;
    const minTx = Math.floor((this.x - halfW + 2) / TILE_SIZE);
    const maxTx = Math.floor((this.x + halfW - 2) / TILE_SIZE);
    if (this.vy >= 0) {
      const footTy = Math.floor(this.y / TILE_SIZE);
      for (let checkTx = minTx; checkTx <= maxTx; checkTx++) {
        if (world.isSolidForZombie(checkTx, footTy)) {
          this.y = footTy * TILE_SIZE;
          this.vy = 0;
          if (
            isNight &&
            world.getTile(checkTx, footTy) === TileType.HATCH_CLOSED &&
            player.y > this.y + 16 &&
            Math.abs(player.x - this.x) < 120
          ) {
            this.attackHatchIfPresent(checkTx, footTy, dt, world, particles);
          }
          break;
        }
      }
    } else {
      const headTy = Math.floor((this.y - this.height) / TILE_SIZE);
      for (let checkTx = minTx; checkTx <= maxTx; checkTx++) {
        if (world.isSolidForZombie(checkTx, headTy)) {
          this.y = (headTy + 1) * TILE_SIZE + this.height;
          this.vy = 0;
          break;
        }
      }
    }

    if (Math.abs(this.vx) > 6) {
      this.walkAnim += dt * 8;
    }

    // Melee attack on adjacent friendly
    if (this.attackCooldown <= 0) {
      if (
        Math.abs(player.x - this.x) < this.width * 0.5 + 14 &&
        Math.abs(player.y - this.y) < 28 &&
        player.invulnTimer <= 0
      ) {
        player.hp = Math.max(0, player.hp - this.damage);
        player.invulnTimer = 0.55;
        this.attackCooldown = 0.95;
        particles.spawnBlood(player.x, player.y - 14, 5);
        particles.spawnText(player.x, player.y - 32, `-${this.damage}`, '#ef4444', 0.85, true);
        return;
      }

      for (const c of companions) {
        if (!c.rescued || c.downed) continue;
        if (Math.abs(c.x - this.x) < this.width * 0.5 + 14 && Math.abs(c.y - this.y) < 28) {
          c.takeDamage(this.damage, particles);
          this.attackCooldown = 1.0;
          break;
        }
      }
    }
  }

  private attackHatchIfPresent(
    tx: number,
    ty: number,
    dt: number,
    world: World,
    particles: ParticleSystem,
  ): void {
    if (world.getTile(tx, ty) !== TileType.HATCH_CLOSED) return;
    const hatchMult = this.type === 'brute' ? 2.5 : 1.0;
    const broke = world.damageHatch(tx, ty, this.damage * hatchMult * dt * 0.75);
    if (Math.random() < 0.08) {
      particles.spawnDirt((tx + 0.5) * TILE_SIZE, (ty + 0.5) * TILE_SIZE, '#92400e', 2);
    }
    if (broke) {
      particles.spawnDirt((tx + 0.5) * TILE_SIZE, (ty + 0.5) * TILE_SIZE, '#78350f', 12);
      particles.spawnText(
        (tx + 0.5) * TILE_SIZE,
        ty * TILE_SIZE - 8,
        'HATCH BREACHED!',
        '#f87171',
        1.5,
        true,
      );
      AudioSFX.playBreak();
    }
  }
}
