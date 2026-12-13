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
  readonly helipadTx = 86;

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
    // 1. Base strata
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
        } else if (y <= this.surfaceY + 8) {
          this.setTile(x, y, TileType.DIRT);
        } else if (y <= this.surfaceY + 19) {
          // Slightly organic transition
          const noise = Math.sin(x * 0.35) * 1.4;
          this.setTile(x, y, y + noise <= this.surfaceY + 9 ? TileType.DIRT : TileType.CLAY);
        } else {
          const noise = Math.cos(x * 0.25) * 1.5;
          this.setTile(x, y, y + noise <= this.surfaceY + 20 ? TileType.CLAY : TileType.ROCK);
        }
      }
    }

    // 2. Starter surface hatch & cozy dugout at center (x = 60)
    const cx = 60;
    this.setTile(cx, this.surfaceY, TileType.HATCH_CLOSED);
    this.setTile(cx, this.surfaceY + 1, TileType.TUNNEL);
    for (let dx = -2; dx <= 2; dx++) {
      this.setTile(cx + dx, this.surfaceY + 2, TileType.TUNNEL);
      this.setTile(cx + dx, this.surfaceY + 3, TileType.TUNNEL);
    }

    // 3. Surface landmarks (avoid blocking starter hatch x=60 and helipad x=84..89)
    this.landmarks.push({ tx: 16, kind: 'house', widthTiles: 5 });
    this.landmarks.push({ tx: 30, kind: 'car', widthTiles: 3 });
    this.landmarks.push({ tx: 42, kind: 'tree', widthTiles: 2 });
    this.landmarks.push({ tx: 52, kind: 'lamp', widthTiles: 1 });
    this.landmarks.push({ tx: 68, kind: 'lamp', widthTiles: 1 });
    this.landmarks.push({ tx: 73, kind: 'house', widthTiles: 5 });
    this.landmarks.push({ tx: this.helipadTx - 2, kind: 'helipad', widthTiles: 5 });
    this.landmarks.push({ tx: 100, kind: 'car', widthTiles: 3 });
    this.landmarks.push({ tx: 109, kind: 'tree', widthTiles: 2 });

    // 4. Surface supply crates (initial loot runs)
    const crateXs = [14, 24, 35, 47, 74, 82, 95, 105, 113];
    crateXs.forEach((tx, idx) => {
      this.lootSpots.push({
        id: `surface_${idx}`,
        x: (tx + 0.5) * TILE_SIZE,
        y: this.surfaceY * TILE_SIZE,
        kind: 'surface_crate',
        opened: false,
      });
    });

    // 5. Three Survivor Chambers: Shane, Dad, Jim
    const shaneTx = this.randInt(38, 49);
    const shaneTy = this.randInt(this.surfaceY + 6, this.surfaceY + 9);
    this.carveChamber('shane', shaneTx, shaneTy);

    const dadTx = this.randInt(70, 86);
    const dadTy = this.randInt(this.surfaceY + 13, this.surfaceY + 17);
    this.carveChamber('dad', dadTx, dadTy);

    const jimTx = this.randInt(25, 45);
    const jimTy = this.randInt(this.surfaceY + 21, this.surfaceY + 25);
    this.carveChamber('jim', jimTx, jimTy);

    // 6. Buried weapon caches across strata
    const cacheSpecs: Array<{
      txRange: [number, number];
      tyRange: [number, number];
      weapon: WeaponId;
    }> = [
      // Topsoil: Fire Axe & Pistol
      { txRange: [50, 56], tyRange: [this.surfaceY + 4, this.surfaceY + 7], weapon: 'axe' },
      { txRange: [65, 76], tyRange: [this.surfaceY + 5, this.surfaceY + 8], weapon: 'pistol' },
      { txRange: [18, 32], tyRange: [this.surfaceY + 5, this.surfaceY + 8], weapon: 'axe' },
      // Clay: Katana & Shotgun + duplicate pistol
      { txRange: [44, 58], tyRange: [this.surfaceY + 11, this.surfaceY + 15], weapon: 'sword' },
      { txRange: [62, 74], tyRange: [this.surfaceY + 12, this.surfaceY + 17], weapon: 'shotgun' },
      { txRange: [20, 36], tyRange: [this.surfaceY + 12, this.surfaceY + 17], weapon: 'pistol' },
      { txRange: [88, 106], tyRange: [this.surfaceY + 11, this.surfaceY + 16], weapon: 'sword' },
      // Deep Rock: Assault Rifle & spare high-tier weapons for squad scaling
      { txRange: [50, 68], tyRange: [this.surfaceY + 21, this.surfaceY + 26], weapon: 'rifle' },
      { txRange: [75, 96], tyRange: [this.surfaceY + 22, this.surfaceY + 28], weapon: 'shotgun' },
      { txRange: [16, 36], tyRange: [this.surfaceY + 24, this.surfaceY + 30], weapon: 'rifle' },
      { txRange: [48, 74], tyRange: [this.surfaceY + 28, this.surfaceY + 32], weapon: 'rifle' },
    ];

    cacheSpecs.forEach((spec, idx) => {
      const tx = this.pickFreeCacheTile(spec.txRange, spec.tyRange);
      // Carve a tiny 1-tile pocket or leave embedded? Carve a 2x1 pocket with bunker frame so it's exciting to breach!
      this.setTile(tx.tx, tx.ty, TileType.TUNNEL);
      if (tx.tx + 1 < this.width - 2) {
        this.setTile(tx.tx + 1, tx.ty, TileType.TUNNEL);
      }
      this.lootSpots.push({
        id: `cache_${idx}`,
        x: (tx.tx + 0.5) * TILE_SIZE,
        y: (tx.ty + 1) * TILE_SIZE,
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
    for (let attempt = 0; attempt < 25; attempt++) {
      const tx = this.randInt(txRange[0], txRange[1]);
      const ty = this.randInt(tyRange[0], tyRange[1]);
      const nearChamber = this.chambers.some(
        (c) => Math.abs(c.tx - tx) < 5 && Math.abs(c.ty - ty) < 4,
      );
      const nearLoot = this.lootSpots.some(
        (l) =>
          Math.abs(Math.floor(l.x / TILE_SIZE) - tx) < 5 &&
          Math.abs(Math.floor(l.y / TILE_SIZE) - ty) < 4,
      );
      if (!nearChamber && !nearLoot) {
        return { tx, ty };
      }
    }
    return {
      tx: Math.floor((txRange[0] + txRange[1]) / 2),
      ty: Math.floor((tyRange[0] + tyRange[1]) / 2),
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
    let tx = this.randInt(10, this.width - 12);
    if (Math.abs(tx - 60) < 4) tx += 8;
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
}
