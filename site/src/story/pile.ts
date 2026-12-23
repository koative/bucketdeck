// The opening pile: files as discs in a round-bottomed bucket, moved by position-based dynamics.
import type { Box, Walls } from './layouts';

export class Pile {
  readonly x: Float32Array;
  readonly y: Float32Array;
  private readonly px: Float32Array;
  private readonly py: Float32Array;
  readonly angle: Float32Array;
  awake = true;
  private still = 0;
  private steps = 0;

  constructor(
    readonly radii: number[],
    private walls: Walls,
    seedHeight: number,
  ) {
    const count = radii.length;
    this.x = new Float32Array(count);
    this.y = new Float32Array(count);
    this.angle = new Float32Array(count);
    // A fixed scatter above the opening, so every visit gets the same pile.
    let state = 7;
    const random = () => (state = (state * 16_807) % 2_147_483_647) / 2_147_483_647;
    for (let i = 0; i < count; i++) {
      this.x[i] = walls.x + (random() - 0.5) * walls.width * 0.72;
      this.y[i] = -random() * seedHeight - 20;
      this.angle[i] = random() * 6.3;
    }
    this.px = this.x.slice();
    this.py = this.y.slice();
  }

  /** One sixtieth of a second. `pointer` pushes discs aside. */
  step(pointer?: { x: number; y: number; reach: number }) {
    const { x, y, px, py, radii } = this;
    const count = radii.length;
    const cell = Math.max(...radii) * 2;
    let fastest = 0;
    for (let i = 0; i < count; i++) {
      const vx = (x[i] - px[i]) * 0.985;
      const vy = Math.min(26, (y[i] - py[i]) * 0.992);
      px[i] = x[i];
      py[i] = y[i];
      x[i] += vx;
      y[i] += vy + 0.62;
    }
    for (let pass = 0; pass < 5; pass++) {
      const grid = new Map<number, number[]>();
      for (let i = 0; i < count; i++) {
        const id = Math.floor(x[i] / cell) * 4096 + Math.floor(y[i] / cell);
        const bucket = grid.get(id);
        if (bucket) bucket.push(i);
        else grid.set(id, [i]);
      }
      for (let i = 0; i < count; i++) {
        const column = Math.floor(x[i] / cell);
        const row = Math.floor(y[i] / cell);
        for (let a = -1; a <= 1; a++)
          for (let b = -1; b <= 1; b++)
            for (const j of grid.get((column + a) * 4096 + row + b) ?? []) {
              if (j <= i) continue;
              const dx = x[j] - x[i];
              const dy = y[j] - y[i];
              const reach = radii[i] + radii[j];
              const distance2 = dx * dx + dy * dy;
              if (distance2 >= reach * reach || distance2 === 0) continue;
              const distance = Math.sqrt(distance2);
              // The heavier disc moves less, which settles the pile sooner.
              const mass = radii[j] ** 2 / (radii[i] ** 2 + radii[j] ** 2);
              const push = ((reach - distance) / distance) * 0.9;
              x[i] -= dx * push * mass;
              y[i] -= dy * push * mass;
              x[j] += dx * push * (1 - mass);
              y[j] += dy * push * (1 - mass);
            }
      }
      for (let i = 0; i < count; i++) this.contain(i, pointer);
    }
    for (let i = 0; i < count; i++) {
      const moved = x[i] - px[i];
      this.angle[i] += moved / (radii[i] * 2);
      fastest = Math.max(fastest, Math.abs(moved) + Math.abs(y[i] - py[i]));
    }
    this.still = fastest < 0.75 ? this.still + 1 : 0;
    // A dense pile keeps trembling a little; ten seconds is enough for it.
    this.awake = this.still < 20 && ++this.steps < 600;
  }

  wake() {
    this.awake = true;
    this.still = 0;
    this.steps = 0;
  }

  private contain(i: number, pointer?: { x: number; y: number; reach: number }) {
    const { x, y, radii, walls } = this;
    if (pointer) {
      const dx = x[i] - pointer.x;
      const dy = y[i] - pointer.y;
      const distance = Math.hypot(dx, dy) || 1;
      if (distance < pointer.reach) {
        const push = ((pointer.reach - distance) / distance) * 0.12;
        x[i] += dx * push;
        y[i] += dy * push;
      }
    }
    const radius = walls.width / 2;
    const limit = radius - radii[i];
    const centre = walls.bottom - radius;
    if (y[i] < centre) {
      x[i] = Math.min(walls.x + limit, Math.max(walls.x - limit, x[i]));
    } else {
      const dx = x[i] - walls.x;
      const dy = y[i] - centre;
      const distance = Math.hypot(dx, dy);
      if (distance > limit) {
        x[i] = walls.x + (dx / distance) * limit;
        y[i] = centre + (dy / distance) * limit;
      }
    }
  }

  settle() {
    while (this.awake) this.step();
    return this;
  }

  box(i: number): Box {
    const side = this.radii[i] * 1.74;
    return { x: this.x[i], y: this.y[i], w: side, h: side, r: side * 0.2, alpha: 1, angle: this.angle[i] };
  }
}
