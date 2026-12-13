export interface Particle {
  x: number;
  y: number;
  vx: number;
  vy: number;
  size: number;
  color: string;
  life: number;
  maxLife: number;
  gravity: number;
}

export interface FloatingText {
  x: number;
  y: number;
  vy: number;
  text: string;
  color: string;
  life: number;
  maxLife: number;
  bold?: boolean;
}

export interface SlashArc {
  x: number;
  y: number;
  angle: number;
  radius: number;
  color: string;
  life: number;
  maxLife: number;
}

export class ParticleSystem {
  particles: Particle[] = [];
  texts: FloatingText[] = [];
  slashes: SlashArc[] = [];

  spawnDirt(x: number, y: number, color: string, count = 8): void {
    for (let i = 0; i < count; i++) {
      const ang = Math.random() * Math.PI * 2;
      const spd = 40 + Math.random() * 110;
      this.particles.push({
        x,
        y,
        vx: Math.cos(ang) * spd,
        vy: Math.sin(ang) * spd - 45,
        size: 2 + Math.random() * 3.5,
        color,
        life: 0.35 + Math.random() * 0.3,
        maxLife: 0.65,
        gravity: 340,
      });
    }
  }

  spawnBlood(x: number, y: number, count = 7): void {
    for (let i = 0; i < count; i++) {
      const ang = Math.random() * Math.PI * 2;
      const spd = 45 + Math.random() * 125;
      this.particles.push({
        x,
        y,
        vx: Math.cos(ang) * spd,
        vy: Math.sin(ang) * spd - 35,
        size: 2 + Math.random() * 3,
        color: i % 3 === 0 ? '#991b1b' : '#dc2626',
        life: 0.3 + Math.random() * 0.25,
        maxLife: 0.55,
        gravity: 300,
      });
    }
  }

  spawnMuzzleFlash(x: number, y: number, angle: number): void {
    for (let i = 0; i < 6; i++) {
      const spread = angle + (Math.random() - 0.5) * 0.55;
      const spd = 90 + Math.random() * 140;
      this.particles.push({
        x,
        y,
        vx: Math.cos(spread) * spd,
        vy: Math.sin(spread) * spd,
        size: 2 + Math.random() * 2.5,
        color: i % 2 === 0 ? '#fef08a' : '#f97316',
        life: 0.1 + Math.random() * 0.08,
        maxLife: 0.18,
        gravity: 0,
      });
    }
  }

  spawnFlareSmoke(x: number, y: number, color = '#4ade80'): void {
    this.particles.push({
      x: x + (Math.random() - 0.5) * 8,
      y,
      vx: (Math.random() - 0.5) * 22,
      vy: -35 - Math.random() * 35,
      size: 4 + Math.random() * 4,
      color,
      life: 0.9 + Math.random() * 0.5,
      maxLife: 1.4,
      gravity: -15,
    });
  }

  spawnText(
    x: number,
    y: number,
    text: string,
    color = '#fef08a',
    life = 1.0,
    bold = false,
  ): void {
    this.texts.push({
      x,
      y,
      vy: -34,
      text,
      color,
      life,
      maxLife: life,
      bold,
    });
  }

  spawnSlash(x: number, y: number, angle: number, radius: number, color: string): void {
    this.slashes.push({
      x,
      y,
      angle,
      radius,
      color,
      life: 0.15,
      maxLife: 0.15,
    });
  }

  update(dt: number): void {
    for (let i = this.particles.length - 1; i >= 0; i--) {
      const p = this.particles[i];
      p.life -= dt;
      if (p.life <= 0) {
        this.particles.splice(i, 1);
        continue;
      }
      p.vy += p.gravity * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
    }

    for (let i = this.texts.length - 1; i >= 0; i--) {
      const t = this.texts[i];
      t.life -= dt;
      if (t.life <= 0) {
        this.texts.splice(i, 1);
        continue;
      }
      t.y += t.vy * dt;
    }

    for (let i = this.slashes.length - 1; i >= 0; i--) {
      this.slashes[i].life -= dt;
      if (this.slashes[i].life <= 0) {
        this.slashes.splice(i, 1);
      }
    }
  }

  clear(): void {
    this.particles.length = 0;
    this.texts.length = 0;
    this.slashes.length = 0;
  }
}
