export const TILE_SIZE = 32;
export const WORLD_W = 120;
export const WORLD_H = 46;
export const SURFACE_Y = 11;

export enum TileType {
  SKY = 0,
  TUNNEL = 1,
  GRASS = 2,
  DIRT = 3,
  CLAY = 4,
  ROCK = 5,
  BEDROCK = 6,
  BUNKER_WALL = 7,
  HATCH_CLOSED = 8,
  HATCH_OPEN = 9,
}

export type WeaponId = 'shovel' | 'axe' | 'sword' | 'pistol' | 'shotgun' | 'rifle';

export type WeaponCategory = 'melee' | 'ranged';

export interface WeaponDef {
  id: WeaponId;
  tier: number;
  name: string;
  shortName: string;
  icon: string;
  category: WeaponCategory;
  digPower: number;
  damage: number;
  knockback: number;
  cooldown: number;
  range: number;
  cleaveCount?: number;
  critChance?: number;
  critMult?: number;
  magSize?: number;
  reloadTime?: number;
  pellets?: number;
  spread?: number;
  projSpeed?: number;
  automatic?: boolean;
  color: string;
}

export type CompanionId = 'shane' | 'dad' | 'jim';

export type SquadOrder = 'follow' | 'hold';

export type ZombieType = 'walker' | 'runner' | 'brute' | 'crawler';

export type GamePhase = 'title' | 'playing' | 'paused' | 'victory' | 'gameover';

export interface LootSpot {
  id: string;
  x: number;
  y: number;
  kind: 'surface_crate' | 'airdrop' | 'buried_cache';
  opened: boolean;
  guaranteedWeapon?: WeaponId;
  parachuteY?: number;
}

export interface SurvivorChamber {
  companionId: CompanionId;
  tx: number;
  ty: number;
  rescued: boolean;
}

export interface SurfaceLandmark {
  tx: number;
  kind: 'house' | 'car' | 'lamp' | 'tree' | 'helipad';
  widthTiles: number;
}

export interface Projectile {
  x: number;
  y: number;
  vx: number;
  vy: number;
  damage: number;
  knockback: number;
  life: number;
  fromCompanion: boolean;
  color: string;
}

export interface ToastMessage {
  id: number;
  text: string;
  ttl: number;
  color?: string;
}

export interface SaveData {
  bestDays: number;
  bestKills: number;
  bestDepth: number;
  extractedCount: number;
}

export interface RunStats {
  daysSurvived: number;
  kills: number;
  maxDepthMeters: number;
  weaponsUnlocked: number;
  companionsRescued: number;
  extracted: boolean;
}
