import { Companion } from './Companion';
import { Player } from './Player';
import { WEAPONS, WEAPON_ORDER } from './Weapons';
import {
  GamePhase,
  RunStats,
  SaveData,
  SquadOrder,
  ToastMessage,
} from './types';

export interface HudCallbacks {
  onStartGame: () => void;
  onResume: () => void;
  onRestart: () => void;
  onContinueEndless: () => void;
  onToggleMute: () => void;
  onTogglePause: () => void;
  onSelectSlot: (idx: number) => void;
}

export class HUD {
  private readonly hudRoot: HTMLElement;
  private readonly overlayRoot: HTMLElement;
  private lastPhase: GamePhase | null = null;
  private lastHudTick = 0;

  constructor(private readonly callbacks: HudCallbacks) {
    const hud = document.getElementById('hud-root');
    const overlay = document.getElementById('overlay-root');
    if (!hud || !overlay) {
      throw new Error('Missing #hud-root or #overlay-root');
    }
    this.hudRoot = hud;
    this.overlayRoot = overlay;
  }

  updateHUD(params: {
    player: Player;
    companions: Companion[];
    squadOrder: SquadOrder;
    day: number;
    dayTime: number;
    endlessMode: boolean;
    extractionActive: boolean;
    extractionProgress: number;
    promptText: string | null;
    toasts: ToastMessage[];
    muted: boolean;
    kills: number;
    force?: boolean;
  }): void {
    const now = performance.now();
    if (!params.force && now - this.lastHudTick < 80) return;
    this.lastHudTick = now;

    const { player, companions } = params;
    const rescuedCount = companions.filter((c) => c.rescued).length;
    const squadPower = 1 + rescuedCount;
    const isNight = params.dayTime >= 0.65;
    const isDusk = params.dayTime >= 0.52 && params.dayTime < 0.65;
    const phaseText = isNight ? 'BLOOD NIGHT' : isDusk ? 'DUSK APPROACHING' : 'DAYLIGHT';
    const phaseCls = isNight ? 'phase-night' : isDusk ? 'phase-dusk' : '';

    const dayLabel = params.endlessMode ? `ENDLESS DAY ${params.day}` : `DAY ${params.day} / 7`;
    const activeWep = player.getActiveWeaponDef();

    this.hudRoot.innerHTML = `
      <div class="hud-top">
        <div class="hud-card hud-vitals">
          <div class="hud-player-title">
            <span>JAYCE</span>
            <span>KILLS: ${params.kills}</span>
          </div>
          <div class="bar-wrap">
            <div class="bar-label"><span>HEALTH</span><span>${Math.ceil(player.hp)} / ${player.maxHp}</span></div>
            <div class="bar-track"><div class="bar-fill bar-hp" style="width:${(player.hp / player.maxHp) * 100}%"></div></div>
          </div>
          <div class="bar-wrap">
            <div class="bar-label"><span>HUNGER</span><span>${Math.ceil(player.hunger)} / ${player.maxHunger}</span></div>
            <div class="bar-track"><div class="bar-fill bar-hunger" style="width:${(player.hunger / player.maxHunger) * 100}%"></div></div>
          </div>
          <div class="resource-row">
            <span class="res-pill"><span class="res-key">[G]</span> Food ${player.food}</span>
            <span class="res-pill"><span class="res-key">[H]</span> Med ${player.medkits}</span>
            <span class="res-pill"><span class="res-key">[E]</span> Wood ${player.wood}</span>
            <span class="res-pill">Ammo ${player.ammo}</span>
          </div>
        </div>

        <div class="hud-card hud-center">
          <div class="day-badge">${dayLabel}</div>
          <div class="phase-label ${phaseCls}">${isNight ? '🌙' : '☀'} ${phaseText}</div>
          <div class="day-progress-track">
            <div class="day-progress-fill" style="width:${Math.min(100, params.dayTime * 100)}%"></div>
          </div>
          ${
            params.extractionActive
              ? `<div class="extract-banner">🚁 HELIPAD ACTIVE! Hold zone: ${Math.floor(params.extractionProgress)} / 15s</div>`
              : ''
          }
        </div>

        <div class="hud-squad-wrap">
          <div class="hud-controls-mini">
            <button class="icon-btn" id="btn-mute">${params.muted ? '🔇 Muted' : '🔊 SFX [M]'}</button>
            <button class="icon-btn" id="btn-pause">⏸ Pause [Esc]</button>
          </div>
          <div class="hud-card hud-squad">
            <div class="squad-header">
              <span>FAMILY SQUAD</span>
              <span class="power-badge">POWER x${squadPower}</span>
            </div>
            <div class="order-badge">[F] ORDER: ${params.squadOrder === 'follow' ? 'FOLLOW JAYCE' : 'HOLD POSITION'}</div>
            ${companions
              .map((c) => {
                if (!c.rescued) {
                  return `
                    <div class="companion-row locked">
                      <div class="companion-top">
                        <span>${c.name} (${c.profile.role.split('·')[0].trim()})</span>
                        <span class="companion-weapon">TRAPPED BELOW</span>
                      </div>
                    </div>
                  `;
                }
                const cls = c.downed ? 'companion-row downed' : 'companion-row';
                const wepName = WEAPONS[c.weapon].shortName;
                return `
                  <div class="${cls}">
                    <div class="companion-top">
                      <span>${c.name}</span>
                      <span class="companion-weapon">${c.downed ? 'DOWN! [E]' : wepName}</span>
                    </div>
                    <div class="bar-track" style="height:5px;">
                      <div class="bar-fill bar-hp" style="width:${(c.hp / c.maxHp) * 100}%"></div>
                    </div>
                  </div>
                `;
              })
              .join('')}
          </div>
        </div>
      </div>

      <div class="hud-bottom">
        <div class="toast-stack">
          ${params.toasts
            .slice(-3)
            .map((t) => `<div class="toast-msg" style="color:${t.color ?? '#f9fafb'}">${t.text}</div>`)
            .join('')}
        </div>
        ${params.promptText ? `<div class="prompt-pill">${params.promptText}</div>` : ''}
        <div class="hotbar">
          ${WEAPON_ORDER.map((id, i) => {
            const def = WEAPONS[id];
            const unlocked = player.unlockedWeapons.has(id);
            const active = player.activeWeapon === id;
            const cls = `slot ${unlocked ? '' : 'locked'} ${active ? 'active' : ''}`;
            let sub = 'Locked';
            if (unlocked) {
              if (def.category === 'ranged') {
                sub =
                  player.reloadTimer > 0 && player.reloadingWeapon === id
                    ? 'Reloading'
                    : `${player.magazines[id]}/${def.magSize}`;
              } else {
                sub = def.digPower >= 1 ? `Dig ${def.digPower}x` : `Melee`;
              }
            }
            return `
              <div class="${cls}" data-slot="${i}">
                <span class="slot-num">${i + 1}</span>
                <span class="slot-icon">${def.icon}</span>
                <span class="slot-name">${def.shortName}</span>
                <span class="slot-sub">${sub}</span>
              </div>
            `;
          }).join('')}
        </div>
        <div class="controls-hint">
          [A/D] Move · [W/S] Climb/Jump · [LMB] Attack/Dig · [RMB] Quick-Dig · [E] Loot/Hatch/Rescue · [F] Squad · [R] Reload (${activeWep.name})
        </div>
      </div>
    `;

    document.getElementById('btn-mute')?.addEventListener('click', () => this.callbacks.onToggleMute());
    document.getElementById('btn-pause')?.addEventListener('click', () => this.callbacks.onTogglePause());
    this.hudRoot.querySelectorAll<HTMLElement>('.slot').forEach((el) => {
      el.addEventListener('click', () => {
        const idx = Number(el.dataset.slot);
        this.callbacks.onSelectSlot(idx);
      });
    });
  }

  renderOverlay(phase: GamePhase, save: SaveData, stats?: RunStats): void {
    if (this.lastPhase === phase && phase === 'playing') return;
    this.lastPhase = phase;

    if (phase === 'playing') {
      this.overlayRoot.classList.remove('active');
      this.overlayRoot.innerHTML = '';
      return;
    }

    this.overlayRoot.classList.add('active');

    if (phase === 'title') {
      this.overlayRoot.innerHTML = `
        <div class="modal-card">
          <div>
            <h1 class="game-title">JAYCE'S ZOMBIE ADVENTURE</h1>
            <p class="subtitle">
              Start underground with only a shovel. Tunnel through soil and rock to avoid night hordes,
              surface for vital food, medkits, and ammo, uncover powerful weapons, and rescue
              <strong>Shane</strong>, <strong>Dad</strong>, and <strong>Jim</strong> before Day 7 Extraction!
            </p>
          </div>
          <div class="grid-2">
            <div class="info-box">
              <h3>Controls</h3>
              <div class="key-list">
                <span class="kbd">A / D</span><span>Move left / right</span>
                <span class="kbd">W / S</span><span>Climb shafts / Jump</span>
                <span class="kbd">L-Click</span><span>Dig (Shovel/Axe) or Attack</span>
                <span class="kbd">R-Click</span><span>Quick-dig anytime</span>
                <span class="kbd">E</span><span>Loot, Rescue, Build/Toggle Hatch</span>
                <span class="kbd">F</span><span>Squad: Follow / Hold Position</span>
                <span class="kbd">1 - 6</span><span>Switch Weapon</span>
                <span class="kbd">G / H / R</span><span>Eat / Medkit / Reload</span>
              </div>
            </div>
            <div class="info-box">
              <h3>Survival Tips</h3>
              <ul style="padding-left:16px; display:flex; flex-direction:column; gap:5px;">
                <li>Keep surface hatches closed at night—crawlers can drop down open shafts.</li>
                <li>Dig toward blue <strong>SOS</strong> pings to rescue Shane, Dad, and Jim.</li>
                <li>Extra buried weapon caches automatically upgrade your squad's guns &amp; melee!</li>
                <li>Reach the surface Helipad on <strong>Day 7</strong> to extract—or keep going in Endless Mode.</li>
              </ul>
            </div>
          </div>
          ${
            save.bestDays > 0
              ? `<div class="stats-grid">
                  <div class="stat-tile"><div class="stat-val">${save.bestDays}</div><div class="stat-lbl">Best Days</div></div>
                  <div class="stat-tile"><div class="stat-val">${save.bestKills}</div><div class="stat-lbl">Best Kills</div></div>
                  <div class="stat-tile"><div class="stat-val">${save.bestDepth}m</div><div class="stat-lbl">Max Depth</div></div>
                  <div class="stat-tile"><div class="stat-val">${save.extractedCount}</div><div class="stat-lbl">Extractions</div></div>
                </div>`
              : ''
          }
          <div class="btn-row">
            <button class="btn btn-primary" id="btn-start-game">Start Digging</button>
          </div>
        </div>
      `;
      document.getElementById('btn-start-game')?.addEventListener('click', () => this.callbacks.onStartGame());
    } else if (phase === 'paused') {
      this.overlayRoot.innerHTML = `
        <div class="modal-card" style="max-width:440px;">
          <h2 class="game-title" style="font-size:30px;">PAUSED</h2>
          <p class="subtitle">Take a breather underground, Jayce.</p>
          <div class="btn-row">
            <button class="btn btn-primary" id="btn-resume">Resume</button>
            <button class="btn btn-secondary" id="btn-restart">Restart Run</button>
          </div>
        </div>
      `;
      document.getElementById('btn-resume')?.addEventListener('click', () => this.callbacks.onResume());
      document.getElementById('btn-restart')?.addEventListener('click', () => this.callbacks.onRestart());
    } else if (phase === 'victory' && stats) {
      this.overlayRoot.innerHTML = `
        <div class="modal-card">
          <h2 class="game-title">EXTRACTED!</h2>
          <p class="subtitle">
            Jayce${stats.companionsRescued > 0 ? ' and the squad' : ''} made it onto the Day 7 rescue chopper!
            Want to push your luck in Endless Mode or start a fresh run?
          </p>
          ${this.statsMarkup(stats)}
          <div class="btn-row">
            <button class="btn btn-success" id="btn-endless">Continue in Endless Mode</button>
            <button class="btn btn-secondary" id="btn-restart">Play Again</button>
          </div>
        </div>
      `;
      document.getElementById('btn-endless')?.addEventListener('click', () => this.callbacks.onContinueEndless());
      document.getElementById('btn-restart')?.addEventListener('click', () => this.callbacks.onRestart());
    } else if (phase === 'gameover' && stats) {
      this.overlayRoot.innerHTML = `
        <div class="modal-card">
          <h2 class="game-title" style="background:linear-gradient(135deg,#fca5a5,#dc2626);-webkit-background-clip:text;-webkit-text-fill-color:transparent;">OVERRUN</h2>
          <p class="subtitle">The horde got Jayce on Day ${stats.daysSurvived}. Grab your shovel and dig smarter next time!</p>
          ${this.statsMarkup(stats)}
          <div class="btn-row">
            <button class="btn btn-primary" id="btn-restart">Try Again</button>
          </div>
        </div>
      `;
      document.getElementById('btn-restart')?.addEventListener('click', () => this.callbacks.onRestart());
    }
  }

  private statsMarkup(stats: RunStats): string {
    return `
      <div class="stats-grid">
        <div class="stat-tile"><div class="stat-val">${stats.daysSurvived}</div><div class="stat-lbl">Days</div></div>
        <div class="stat-tile"><div class="stat-val">${stats.kills}</div><div class="stat-lbl">Zombies Killed</div></div>
        <div class="stat-tile"><div class="stat-val">${stats.companionsRescued} / 3</div><div class="stat-lbl">Squad Rescued</div></div>
        <div class="stat-tile"><div class="stat-val">${stats.weaponsUnlocked} / 6</div><div class="stat-lbl">Weapons</div></div>
        <div class="stat-tile"><div class="stat-val">${stats.maxDepthMeters}m</div><div class="stat-lbl">Max Depth</div></div>
      </div>
    `;
  }
}
