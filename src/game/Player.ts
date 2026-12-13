import { SURFACE_Y, TILE_SIZE, TileType, WeaponId } from './types';
import { WEAPONS, WEAPON_ORDER } from './Weapons';
import { World } from './World';

export interface InputState {
  left: boolean;
  right: boolean;
  up: boolean;
  down: boolean;
  jump: boolean;
  mouseDownLeft: boolean;
  mouseDownRight: boolean;
  mouseWorldX: number;
  mouseWorldY: number;
}

export class Player {
  x: number;
  y: number; // Bottom-center feet position in world pixels
  vx = 0;
  vy = 0;
  readonly width = 18;
  readonly height = 28;
  facing = 1;
  onGround = false;
  inTunnel = false;

  hp = 100;
  maxHp = 100;
  hunger = 100;
  maxHunger = 100;

  ammo = 0;
  food = 1;
  medkits = 1;
  wood = 2;

  unlockedWeapons: Set<WeaponId> = new Set(['shovel']);
  activeWeapon: WeaponId = 'shovel';
  magazines: Record<WeaponId, number> = {
    shovel: 0,
    axe: 0,
    sword: 0,
    pistol: 12,
    shotgun: 6,
    rifle: 30,
  };

  attackTimer = 0;
  reloadTimer = 0;
  reloadingWeapon: WeaponId | null = null;
  invulnTimer = 0;
  walkAnim = 0;
  swingAnim = 0;
  maxDepthMeters = 0;

  constructor(world: World) {
    this.x = (world.startTx + 0.5) * TILE_SIZE;
    this.y = world.startFloorTy * TILE_SIZE;
  }

  getBestDigPower(): number {
    let best = WEAPONS.shovel.digPower;
    for (const w of this.unlockedWeapons) {
      if (WEAPONS[w].digPower > best) {
        best = WEAPONS[w].digPower;
      }
    }
    return best;
  }

  getActiveWeaponDef() {
    return WEAPONS[this.activeWeapon];
  }

  selectSlot(index: number): boolean {
    if (index < 0 || index >= WEAPON_ORDER.length) return false;
    const id = WEAPON_ORDER[index];
    if (!this.unlockedWeapons.has(id)) return false;
    if (this.activeWeapon !== id) {
      this.activeWeapon = id;
      this.reloadTimer = 0;
      this.reloadingWeapon = null;
    }
    return true;
  }

  cycleWeapon(dir: number): void {
    const owned = WEAPON_ORDER.filter((w) => this.unlockedWeapons.has(w));
    if (owned.length <= 1) return;
    const idx = owned.indexOf(this.activeWeapon);
    const next = owned[(idx + dir + owned.length) % owned.length];
    this.activeWeapon = next;
    this.reloadTimer = 0;
    this.reloadingWeapon = null;
  }

  unlockWeapon(id: WeaponId): boolean {
    const isNew = !this.unlockedWeapons.has(id);
    this.unlockedWeapons.add(id);
    const def = WEAPONS[id];
    if (def.magSize && isNew) {
      this.magazines[id] = def.magSize;
    }
    if (isNew && def.tier > WEAPONS[this.activeWeapon].tier) {
      this.activeWeapon = id;
    }
    return isNew;
  }

  startReload(): boolean {
    const def = this.getActiveWeaponDef();
    if (def.category !== 'ranged' || !def.magSize || !def.reloadTime) return false;
    if (this.reloadTimer > 0) return false;
    if (this.magazines[def.id] >= def.magSize) return false;
    if (this.ammo <= 0) return false;
    this.reloadingWeapon = def.id;
    this.reloadTimer = def.reloadTime;
    return true;
  }

  useMedkit(): boolean {
    if (this.medkits <= 0 || this.hp >= this.maxHp) return false;
    this.medkits -= 1;
    this.hp = Math.min(this.maxHp, this.hp + 48);
    return true;
  }

  useFood(): boolean {
    if (this.food <= 0 || (this.hunger >= this.maxHunger && this.hp >= this.maxHp)) return false;
    this.food -= 1;
    this.hunger = Math.min(this.maxHunger, this.hunger + 48);
    this.hp = Math.min(this.maxHp, this.hp + 12);
    return true;
  }

  update(dt: number, input: InputState, world: World): void {
    this.attackTimer = Math.max(0, this.attackTimer - dt);
    this.invulnTimer = Math.max(0, this.invulnTimer - dt);
    this.swingAnim = Math.max(0, this.swingAnim - dt);

    if (this.reloadTimer > 0 && this.reloadingWeapon) {
      this.reloadTimer -= dt;
      if (this.reloadTimer <= 0) {
        const def = WEAPONS[this.reloadingWeapon];
        const magSize = def.magSize ?? 0;
        const needed = magSize - this.magazines[def.id];
        const load = Math.min(needed, this.ammo);
        this.magazines[def.id] += load;
        this.ammo -= load;
        this.reloadTimer = 0;
        this.reloadingWeapon = null;
      }
    }

    // Hunger drain (low hunger slows movement slightly; 0 drains HP slowly)
    const moving = input.left || input.right || input.up || input.down;
    const drainRate = moving ? 0.52 : 0.28;
    this.hunger = Math.max(0, this.hunger - drainRate * dt);
    if (this.hunger <= 0) {
      this.hp = Math.max(0, this.hp - 1.8 * dt);
    }

    const hungryFactor = this.hunger < 20 ? 0.78 : 1.0;
    const moveSpeed = 165 * hungryFactor;

    let moveX = 0;
    if (input.left) moveX -= 1;
    if (input.right) moveX += 1;
    this.vx = moveX * moveSpeed;

    // Aim facing toward mouse cursor
    const centerY = this.y - this.height * 0.55;
    this.facing = input.mouseWorldX >= this.x ? 1 : -1;
    void centerY;

    const tx = Math.floor(this.x / TILE_SIZE);
    const bodyTy = Math.floor((this.y - this.height * 0.4) / TILE_SIZE);
    const feetTy = Math.floor((this.y - 2) / TILE_SIZE);
    const headTy = Math.floor((this.y - this.height + 2) / TILE_SIZE);

    const touchingClimbable =
      world.isClimbable(tx, bodyTy) ||
      world.isClimbable(tx, feetTy) ||
      world.isClimbable(tx, headTy);
    this.inTunnel = touchingClimbable;

    if (touchingClimbable) {
      // Effortless ladder/shaft climbing inside dug tunnels & hatches
      const climbSpeed = 148 * hungryFactor;
      if (input.up || input.jump) {
        this.vy = -climbSpeed;
      } else if (input.down) {
        this.vy = climbSpeed;
      } else {
        this.vy *= 0.65;
        if (Math.abs(this.vy) < 8) this.vy = 0;
      }
    } else {
      // Surface gravity & jump
      if ((input.jump || input.up) && this.onGround) {
        this.vy = -315;
        this.onGround = false;
      }
      this.vy = Math.min(540, this.vy + 820 * dt);
    }

    this.moveAndCollide(dt, world);

    if (Math.abs(this.vx) > 10 || (touchingClimbable && Math.abs(this.vy) > 10)) {
      this.walkAnim += dt * 10;
    }

    const depthTiles = Math.max(0, Math.floor(this.y / TILE_SIZE) - SURFACE_Y);
    this.maxDepthMeters = Math.max(this.maxDepthMeters, depthTiles * 2);
  }

  private moveAndCollide(dt: number, world: World): void {
    const halfW = this.width * 0.5;

    // Horizontal step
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

    // Clamp to world borders
    this.x = Math.max(TILE_SIZE + halfW, Math.min((world.width - 1) * TILE_SIZE - halfW, this.x));

    // Vertical step
    this.y += this.vy * dt;
    this.onGround = false;
    const minTx = Math.floor((this.x - halfW + 2) / TILE_SIZE);
    const maxTx = Math.floor((this.x + halfW - 2) / TILE_SIZE);

    if (this.vy >= 0) {
      const footTy = Math.floor(this.y / TILE_SIZE);
      for (let tx = minTx; tx <= maxTx; tx++) {
        if (!world.isPassableForFriendly(tx, footTy)) {
          this.y = footTy * TILE_SIZE;
          this.vy = 0;
          this.onGround = true;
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

    // Auto-step up 1-tile lips when on surface or climbing out of a hatch
    if (this.inTunnel && this.vy < 0) {
      const curTx = Math.floor(this.x / TILE_SIZE);
      const curTy = Math.floor((this.y - 2) / TILE_SIZE);
      if (world.getTile(curTx, curTy) === TileType.SKY && this.y > SURFACE_Y * TILE_SIZE) {
        this.y = SURFACE_Y * TILE_SIZE;
      }
    }
  }
}
