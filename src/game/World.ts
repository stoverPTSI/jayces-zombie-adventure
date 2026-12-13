import {
  CompanionId,
  LootSpot,
  SURFACE_Y,
  SurfaceLandmark,
  SurvivorChamber,
  TILE_SIZE,
  TileType,
  WORLD_H,
  WORLD_W,
  WeaponId,
} from './types';

export class World {
  readonly width = WORLD_W;
  readonly height = WORLD_H;
  readonly surfaceY = SURFACE_Y;
  readonly tiles: TileType[][];
  readonly tileHp: number[][];
  readonly maxHp: number[][];
  readonly light: number[][]; // 0 = hidden, 1 = explored, 2 = lit
  readonly lootSpots: LootSpot[] = [];
  readonly chambers: SurvivorChamber[] = [];
  readonly landmarks: SurfaceLandmark[] = [];
  startTx!: number;
  startFloorTy!: number;
  helipadTx!: number;

  constructor() {
    this.tiles = Array.from({ length: WORLD_H }, () => Array<TileType>(WORLD_W).fill(TileType.SKY));
    this.tileHp = Array.from({ length: WORLD_H }, () => Array<number>(WORLD_W).fill(0));
    this.maxHp = Array.from({ length: WORLD_H }, () => Array<number>(WORLD_W).fill(0));
    this.light = Array.from({ length: WORLD_H }, () => Array<number>(WORLD_W).fill(0));
    this.generate();
  }

  private hardnessFor(type: TileType): number {
    switch (type) {
      case TileType.GRASS:
        return 1.6;
      case TileType.DIRT:
        return 2.0;
      case TileType.CLAY:
        return 4.0;
      case TileType.ROCK:
        return 7.0;
      case TileType.BUNKER_WALL:
        return 9.0;
      case TileType.HATCH_CLOSED:
      case TileType.HATCH_OPEN:
        return 120;
      default:
        return 0;
    }
  }

  setTile(tx: number, ty: number, type: TileType): void {
    if (!this.inBounds(tx, ty)) return;
    this.tiles[ty][tx] = type;
    const hp = this.hardnessFor(type);
    this.tileHp[ty][tx] = hp;
    this.maxHp[ty][tx] = hp;
  }

  inBounds(tx: number, ty: number): boolean {
    return tx >= 0 && ty >= 0 && tx < this.width && ty < this.height;
  }

  getTile(tx: number, ty: number): TileType {
    if (!this.inBounds(tx, ty)) return TileType.BEDROCK;
    return this.tiles[ty][tx];
  }

  isSolid(tx: number, ty: number): boolean {
    const t = this.getTile(tx, ty);
    return (
      t === TileType.GRASS ||
      t === TileType.DIRT ||
      t === TileType.CLAY ||
      t === TileType.ROCK ||
      t === TileType.BEDROCK ||
      t === TileType.BUNKER_WALL ||
      t === TileType.HATCH_CLOSED
    );
  }

  isSolidForZombie(tx: number, ty: number): boolean {
    const t = this.getTile(tx, ty);
    return (
      t === TileType.GRASS ||
      t === TileType.DIRT ||
      t === TileType.CLAY ||
      t === TileType.ROCK ||
      t === TileType.BEDROCK ||
      t === TileType.BUNKER_WALL ||
      t === TileType.HATCH_CLOSED
    );
  }

  isPassableForFriendly(tx: number, ty: number): boolean {
    const t = this.getTile(tx, ty);
    return (
      t === TileType.SKY ||
      t === TileType.TUNNEL ||
      t === TileType.HATCH_OPEN ||
      t === TileType.HATCH_CLOSED
    );
  }

  isDiggable(tx: number, ty: number): boolean {
    if (tx <= 0 || tx >= this.width - 1 || ty < this.surfaceY || ty >= this.height - 1) {
      return false;
    }
    const t = this.getTile(tx, ty);
    return (
      t === TileType.GRASS ||
      t === TileType.DIRT ||
      t === TileType.CLAY ||
      t === TileType.ROCK ||
      t === TileType.BUNKER_WALL
    );
  }

  isClimbable(tx: number, ty: number): boolean {
    const t = this.getTile(tx, ty);
    return t === TileType.TUNNEL || t === TileType.HATCH_OPEN || t === TileType.HATCH_CLOSED;
  }

  private generate(): void {
    // 1. Base strata with randomized geological noise
    const phase1 = Math.random() * Math.PI * 2;
    const phase2 = Math.random() * Math.PI * 2;
    const dirtBase = this.randInt(7, 9);
    const clayBase = this.randInt(18, 21);

    for (let y = 0; y < this.height; y++) {
      for (let x = 0; x < this.width; x++) {
        if (y < this.surfaceY) {
          this.setTile(x, y, TileType.SKY);
          this.light[y][x] = 2;
        } else if (y === this.surfaceY) {
          this.setTile(x, y, TileType.GRASS);
          this.light[y][x] = 2;
        } else if (y === this.height - 1 || x === 0 || x === this.width - 1) {
          this.setTile(x, y, TileType.BEDROCK);
        } else if (y <= this.surfaceY + dirtBase - 2) {
          this.setTile(x, y, TileType.DIRT);
        } else if (y <= this.surfaceY + clayBase - 1) {
          const noise = Math.sin(x * 0.35 + phase1) * 1.6;
          this.setTile(x, y, y + noise <= this.surfaceY + dirtBase ? TileType.DIRT : TileType.CLAY);
        } else {
          const noise = Math.cos(x * 0.25 + phase2) * 1.7;
          this.setTile(x, y, y + noise <= this.surfaceY + clayBase ? TileType.CLAY : TileType.ROCK);
        }
      }
    }

    // 2. Randomized starter surface hatch & dugout
    this.startTx = this.randInt(16, this.width - 17);
    const shaftDepth = this.randInt(1, 2);
    const leftSpan = this.randInt(1, 3);
    const rightSpan = this.randInt(1, 3);

    this.setTile(this.startTx, this.surfaceY, TileType.HATCH_CLOSED);
    for (let dy = 1; dy <= shaftDepth; dy++) {
      this.setTile(this.startTx, this.surfaceY + dy, TileType.TUNNEL);
    }
    for (let dx = -leftSpan; dx <= rightSpan; dx++) {
      const tx = Math.max(2, Math.min(this.width - 3, this.startTx + dx));
      this.setTile(tx, this.surfaceY + shaftDepth + 1, TileType.TUNNEL);
      this.setTile(tx, this.surfaceY + shaftDepth + 2, TileType.TUNNEL);
    }
    this.startFloorTy = this.surfaceY + shaftDepth + 3;

    // 3. Randomized Extraction Helipad (at least 26 tiles from start)
    const helipadCandidates: number[] = [];
    for (let tx = 10; tx <= this.width - 11; tx++) {
      if (Math.abs(tx - this.startTx) >= 26) {
        helipadCandidates.push(tx);
      }
    }
    this.helipadTx = helipadCandidates[this.randInt(0, helipadCandidates.length - 1)];
    this.landmarks.push({ tx: this.helipadTx - 2, kind: 'helipad', widthTiles: 5 });

    // Randomized surface landmarks
    const landmarkPool: Array<{ kind: 'house' | 'car' | 'tree' | 'lamp'; widthTiles: number }> = [
      { kind: 'house', widthTiles: 5 },
      { kind: 'house', widthTiles: 5 },
      { kind: 'car', widthTiles: 3 },
      { kind: 'car', widthTiles: 3 },
      { kind: 'tree', widthTiles: 2 },
      { kind: 'tree', widthTiles: 2 },
      { kind: 'lamp', widthTiles: 1 },
      { kind: 'lamp', widthTiles: 1 },
      { kind: 'tree', widthTiles: 2 },
    ];
    for (const spec of landmarkPool) {
      for (let attempt = 0; attempt < 40; attempt++) {
        const tx = this.randInt(4, this.width - 10);
        const endTx = tx + spec.widthTiles - 1;
        const nearStart = tx <= this.startTx + 4 && endTx >= this.startTx - 4;
        const nearPad = tx <= this.helipadTx + 5 && endTx >= this.helipadTx - 5;
        const overlaps = this.landmarks.some(
          (lm) => tx <= lm.tx + lm.widthTiles + 1 && endTx >= lm.tx - 2,
        );
        if (!nearStart && !nearPad && !overlaps) {
          this.landmarks.push({ tx, kind: spec.kind, widthTiles: spec.widthTiles });
          break;
        }
      }
    }

    // 4. Randomized surface supply crates
    const crateCount = this.randInt(9, 11);
    const crateXs: number[] = [];
    for (let i = 0; i < crateCount; i++) {
      for (let attempt = 0; attempt < 50; attempt++) {
        const tx = this.randInt(6, this.width - 7);
        if (Math.abs(tx - this.startTx) < 6) continue;
        if (crateXs.some((cx) => Math.abs(cx - tx) < 7)) continue;
        crateXs.push(tx);
        this.lootSpots.push({
          id: `surface_${i}`,
          x: (tx + 0.5) * TILE_SIZE,
          y: this.surfaceY * TILE_SIZE,
          kind: 'surface_crate',
          opened: false,
        });
        break;
      }
    }

    // 5. Fully randomized Survivor Chambers: Shane, Dad, Jim (shuffled depths & positions)
    const companions = this.shuffle<CompanionId>(['shane', 'dad', 'jim']);
    const depthBands: Array<[number, number]> = [
      [this.surfaceY + 5, this.surfaceY + 10],
      [this.surfaceY + 12, this.surfaceY + 19],
      [this.surfaceY + 21, this.surfaceY + 29],
    ];

    companions.forEach((compId, idx) => {
      const [minTy, maxTy] = depthBands[idx];
      let chosen: { tx: number; ty: number } | null = null;
      for (let attempt = 0; attempt < 100; attempt++) {
        const tx = this.randInt(6, this.width - 7);
        const ty = this.randInt(minTy, maxTy);
        const distStart = Math.hypot(tx - this.startTx, ty - (this.startFloorTy - 1));
        if (distStart < 12) continue;
        const minSpacing = attempt < 70 ? 18 : 10;
        const tooClose = this.chambers.some((c) => Math.hypot(c.tx - tx, c.ty - ty) < minSpacing);
        if (!tooClose) {
          chosen = { tx, ty };
          break;
        }
      }
      if (!chosen) {
        chosen = {
          tx: this.randInt(6, this.width - 7),
          ty: this.randInt(minTy, maxTy),
        };
      }
      this.carveChamber(compId, chosen.tx, chosen.ty);
    });

    // 6. Fully randomized Buried Weapon Caches across strata
    const firstEarly: WeaponId = Math.random() < 0.5 ? 'axe' : 'pistol';
    const secondEarly: WeaponId = firstEarly === 'axe' ? 'pistol' : 'axe';
    const bonusShallow: WeaponId = Math.random() < 0.5 ? 'axe' : 'sword';
    const bonusMid: WeaponId = Math.random() < 0.5 ? 'sword' : 'shotgun';

    // Early cache 10..22 tiles left or right of startTx
    const leftPossible = this.startTx - 22 >= 6;
    const rightPossible = this.startTx + 22 <= this.width - 8;
    const goLeft = leftPossible && rightPossible ? Math.random() < 0.5 : leftPossible;
    const earlyMinX = goLeft ? Math.max(6, this.startTx - 22) : Math.min(this.width - 8, this.startTx + 10);
    const earlyMaxX = goLeft ? Math.max(6, this.startTx - 10) : Math.min(this.width - 8, this.startTx + 22);

    const cacheSpecs: Array<{
      txRange: [number, number];
      tyRange: [number, number];
      weapon: WeaponId;
    }> = [
      // Near-start early cache
      { txRange: [earlyMinX, earlyMaxX], tyRange: [this.surfaceY + 4, this.surfaceY + 8], weapon: firstEarly },
      // Remaining Shallow caches
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 4, this.surfaceY + 9], weapon: secondEarly },
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 4, this.surfaceY + 9], weapon: bonusShallow },
      // Mid (Clay) caches
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 10, this.surfaceY + 19], weapon: 'sword' },
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 10, this.surfaceY + 19], weapon: 'shotgun' },
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 10, this.surfaceY + 19], weapon: 'pistol' },
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 10, this.surfaceY + 19], weapon: bonusMid },
      // Deep (Rock) caches
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 20, this.surfaceY + 31], weapon: 'rifle' },
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 20, this.surfaceY + 31], weapon: 'shotgun' },
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 20, this.surfaceY + 31], weapon: 'rifle' },
      { txRange: [6, this.width - 8], tyRange: [this.surfaceY + 20, this.surfaceY + 31], weapon: 'rifle' },
    ];

    cacheSpecs.forEach((spec, idx) => {
      const pos = this.pickFreeCacheTile(spec.txRange, spec.tyRange);
      this.setTile(pos.tx, pos.ty, TileType.TUNNEL);
      if (pos.tx + 1 < this.width - 2) {
        this.setTile(pos.tx + 1, pos.ty, TileType.TUNNEL);
      }
      this.lootSpots.push({
        id: `cache_${idx}`,
        x: (pos.tx + 0.5) * TILE_SIZE,
        y: (pos.ty + 1) * TILE_SIZE,
        kind: 'buried_cache',
        opened: false,
        guaranteedWeapon: spec.weapon,
      });
    });
  }

  private pickFreeCacheTile(
    txRange: [number, number],
    tyRange: [number, number],
  ): { tx: number; ty: number } {
    for (let attempt = 0; attempt < 120; attempt++) {
      const tx = this.randInt(txRange[0], txRange[1]);
      const ty = this.randInt(tyRange[0], tyRange[1]);
      if (Math.abs(tx - this.startTx) < 6 && ty <= this.startFloorTy + 2) continue;

      const strict = attempt < 80;
      const chamberSpacing = strict ? 6 : 4;
      const lootSpacing = strict ? 7 : 4;

      const nearChamber = this.chambers.some(
        (c) => Math.hypot(c.tx - tx, c.ty - ty) < chamberSpacing,
      );
      const nearLoot = this.lootSpots.some(
        (l) =>
          Math.hypot(Math.floor(l.x / TILE_SIZE) - tx, Math.floor(l.y / TILE_SIZE) - ty) <
          lootSpacing,
      );
      if (!nearChamber && !nearLoot) {
        return { tx, ty };
      }
    }
    return {
      tx: this.randInt(txRange[0], txRange[1]),
      ty: this.randInt(tyRange[0], tyRange[1]),
    };
  }

  private carveChamber(companionId: CompanionId, tx: number, ty: number): void {
    // Carve 3x2 lit pocket with bunker ceiling/floor accents
    for (let dy = -1; dy <= 0; dy++) {
      for (let dx = -1; dx <= 1; dx++) {
        this.setTile(tx + dx, ty + dy, TileType.TUNNEL);
      }
    }
    // Optional reinforced top tiles for bunker flavor (still diggable!)
    if (companionId === 'jim') {
      for (let dx = -1; dx <= 1; dx++) {
        this.setTile(tx + dx, ty - 2, TileType.BUNKER_WALL);
      }
    }
    this.chambers.push({
      companionId,
      tx,
      ty,
      rescued: false,
    });
  }

  spawnAirdrop(day: number): LootSpot {
    let tx = this.randInt(6, this.width - 7);
    for (let attempt = 0; attempt < 25; attempt++) {
      const candidate = this.randInt(6, this.width - 7);
      if (Math.abs(candidate - this.startTx) >= 5) {
        tx = candidate;
        break;
      }
    }
    const spot: LootSpot = {
      id: `airdrop_${day}_${Math.random().toString(36).slice(2, 6)}`,
      x: (tx + 0.5) * TILE_SIZE,
      y: this.surfaceY * TILE_SIZE,
      kind: 'airdrop',
      opened: false,
      parachuteY: 1 * TILE_SIZE,
    };
    this.lootSpots.push(spot);
    return spot;
  }

  damageTile(tx: number, ty: number, amount: number): { broken: boolean; tile: TileType } {
    const tile = this.getTile(tx, ty);
    if (!this.isDiggable(tx, ty)) return { broken: false, tile };
    this.tileHp[ty][tx] -= amount;
    if (this.tileHp[ty][tx] <= 0) {
      this.setTile(tx, ty, TileType.TUNNEL);
      return { broken: true, tile };
    }
    return { broken: false, tile };
  }

  damageHatch(tx: number, ty: number, amount: number): boolean {
    if (this.getTile(tx, ty) !== TileType.HATCH_CLOSED) return false;
    this.tileHp[ty][tx] -= amount;
    if (this.tileHp[ty][tx] <= 0) {
      this.setTile(tx, ty, TileType.TUNNEL);
      return true;
    }
    return false;
  }

  updateLighting(sources: Array<{ x: number; y: number; radiusTiles: number }>): void {
    // Demote previously lit tiles (2) to explored (1) underground; keep sky/surface lit (2)
    for (let y = 0; y < this.height; y++) {
      for (let x = 0; x < this.width; x++) {
        if (y <= this.surfaceY) {
          this.light[y][x] = 2;
        } else if (this.light[y][x] === 2) {
          this.light[y][x] = 1;
        }
      }
    }

    // Light around dynamic entities + unrescued chambers + unopened buried caches
    const allSources = [...sources];
    for (const ch of this.chambers) {
      if (!ch.rescued) {
        allSources.push({
          x: (ch.tx + 0.5) * TILE_SIZE,
          y: ch.ty * TILE_SIZE,
          radiusTiles: 3.4,
        });
      }
    }
    for (const loot of this.lootSpots) {
      if (loot.kind === 'buried_cache' && !loot.opened) {
        allSources.push({
          x: loot.x,
          y: loot.y - TILE_SIZE * 0.5,
          radiusTiles: 2.3,
        });
      }
    }

    for (const src of allSources) {
      const cx = Math.floor(src.x / TILE_SIZE);
      const cy = Math.floor(src.y / TILE_SIZE);
      const r = Math.ceil(src.radiusTiles);
      for (let dy = -r; dy <= r; dy++) {
        for (let dx = -r; dx <= r; dx++) {
          const tx = cx + dx;
          const ty = cy + dy;
          if (!this.inBounds(tx, ty)) continue;
          if (dx * dx + dy * dy <= src.radiusTiles * src.radiusTiles) {
            this.light[ty][tx] = 2;
          }
        }
      }
    }
  }

  private randInt(min: number, max: number): number {
    return Math.floor(Math.random() * (max - min + 1)) + min;
  }

  private shuffle<T>(arr: T[]): T[] {
    const copy = [...arr];
    for (let i = copy.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [copy[i], copy[j]] = [copy[j], copy[i]];
    }
    return copy;
  }
}
