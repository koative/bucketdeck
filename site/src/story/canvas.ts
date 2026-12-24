import { kinds, type Kind, type Stored } from './bucket';
import { bucketPath, isPhone, layouts, type Scene, type Walls } from './layouts';
import { chapterGround, hiddenColor, onBlue, onPale } from './palette';

/** What the page hands over: `[key, bytes, kind, hidden, photo]`. */
export type Row = [string, number, number, Stored['hidden'] | null, number];

/** How far tiles fade above and below the words. Short below, so on a phone a picture at rest keeps its top edge. */
const fadeAbove = 72;
const fadeBelow = 28;
/** Opaque in the middle with soft edges. A quarter of the size is enough for a blur. */
function softMask(w: number, h: number, side: number): HTMLCanvasElement {
  const mask = Object.assign(document.createElement('canvas'), { width: Math.ceil(w / 4), height: Math.ceil(h / 4) });
  const paint = mask.getContext('2d')!;
  const fill = (gradient: CanvasGradient, start: number, end: number) => {
    for (const [step, alpha] of [[0, 0], [0.4, 0.3], [0.75, 0.85], [1, 1]]) {
      gradient.addColorStop(step * start, `rgb(0 0 0 / ${alpha})`);
      gradient.addColorStop(1 - step * end, `rgb(0 0 0 / ${alpha})`);
    }
    paint.fillStyle = gradient;
    paint.fillRect(0, 0, mask.width, mask.height);
  };
  fill(paint.createLinearGradient(0, 0, 0, mask.height), fadeAbove / h, fadeBelow / h);
  paint.globalCompositeOperation = 'destination-in';
  if (side) fill(paint.createLinearGradient(0, 0, mask.width, 0), side / w, side / w);
  return mask;
}

const smooth = (t: number) => (t < 0.5 ? 4 * t ** 3 : 1 - (-2 * t + 2) ** 3 / 2);
const clamp = (value: number, low = 0, high = 1) => Math.min(high, Math.max(low, value));
const rgb = (hex: string) => [1, 3, 5].map((at) => parseInt(hex.slice(at, at + 2), 16));
const both = Object.fromEntries(kinds.map((kind) => [kind, [rgb(onBlue[kind]), rgb(onPale[kind])]])) as Record<Kind, number[][]>;

/** Down with gravity, one small bounce, still. From 0 to 1. */
const land = (t: number) => (t < 0.64 ? (t / 0.64) ** 2 : 1 - 0.05 * Math.sin(((t - 0.64) / 0.36) * Math.PI));

export function startStory(canvas: HTMLCanvasElement, rows: Row[], sprite: string, thingSprite: string, pictures: string[]) {
  const context = canvas.getContext('2d')!;
  const files: Stored[] = rows.map(([key, bytes, kind, hidden]) => ({ key, bytes, kind: kinds[kind], ...(hidden && { hidden }) }));
  const photo = rows.map((row) => row[4]);
  const photos = new Set(photo.flatMap((index, file) => (index >= 0 ? [file] : [])));
  const stops = [...document.querySelectorAll<HTMLElement>('[data-scene]')];
  const hero = document.querySelector<HTMLElement>('.hero .fine')!;
  const words = [...document.querySelectorAll<HTMLElement>('.story .words')];
  const masks = new Map<HTMLElement, HTMLCanvasElement>();
  // Things are drawn after the tiles they stand on. Which one is in front is the same in every chapter.
  let tilesFirst: number[] = [];
  const still = matchMedia('(prefers-reduced-motion: reduce)');

  let width = 0;
  let height = 0;
  let scenes: Scene[] = [];
  let tops: number[] = [];
  let at = -1;
  let running = 0;
  let onScreen = true;
  let last = 0;
  /** When the files, and then the things on them, started to fall in. */
  let begun = 0;
  let thingsBegun = 0;
  let arrived = false;
  /** The tiles rise a little under the pointer, which it reaches late. */
  let pointer: { x: number; y: number } | undefined;
  const swell = { x: 0, y: 0, force: 0 };

  const small = new Image();
  small.src = sprite;
  small.onload = () => wake();
  const things = new Image();
  things.src = thingSprite;
  things.onload = () => wake();
  // The big pictures only matter once someone scrolls towards them.
  let large: HTMLImageElement[] = [];
  const loadLarge = () => {
    if (large.length) return;
    large = pictures.map((source) => Object.assign(new Image(), { src: source, onload: () => wake() }));
  };

  function resize() {
    const box = canvas.getBoundingClientRect();
    // Something hides the canvas; a pile without walls would never settle.
    if (!box.width || !box.height) return;
    const sameWidth = box.width === width;
    // Phones change the height as their toolbar comes and goes; that isn't a new layout.
    if (sameWidth && Math.abs(box.height - height) < 120 && scenes.length) return measure();
    width = box.width;
    height = box.height;
    const scale = Math.min(devicePixelRatio || 1, 2);
    canvas.width = Math.round(width * scale);
    canvas.height = Math.round(height * scale);
    context.setTransform(scale, 0, 0, scale, 0, 0);
    // Only the first arrival is worth watching.
    if (scenes.length || still.matches || scrollY > height * 0.5) arrived = true;
    scenes = layouts(files, photos, width, height, hero.getBoundingClientRect().bottom - box.top);
    const front = files.map((_, i) => scenes[0].boxes[i].z ?? -1);
    tilesFirst = files.map((_, i) => i).sort((a, b) => front[a] - front[b] || a - b);
    measure();
  }
  const measure = () => {
    masks.clear();
    tops = stops.map((stop) => stop.getBoundingClientRect().top + scrollY);
    wake();
  };

  /** Chapter number with the way to the next one as its fraction. */
  function target(): number {
    let scene = 0;
    for (const top of tops) scene += clamp((innerHeight * 0.96 - (top - scrollY)) / (innerHeight * 0.82));
    return still.matches ? Math.round(scene) : scene;
  }

  function wake() {
    if (!running && onScreen && scenes.length) {
      last = 0;
      running = requestAnimationFrame(frame);
    }
  }

  function frame(time: number) {
    const elapsed = last ? Math.min(50, time - last) : 16.7;
    last = time;
    const goal = target();
    at = at < 0 || still.matches ? goal : at + (goal - at) * (1 - Math.exp(-elapsed / 90));
    if (Math.abs(goal - at) < 0.0005) at = goal;
    if (at > 0.15) loadLarge();
    begun ||= time;
    if (things.complete) thingsBegun ||= Math.max(time, begun + 420);
    arrived ||= at >= 1 || (thingsBegun > 0 && time - thingsBegun > 1500);
    const force = pointer && at < 1 ? 1 : 0;
    const pull = 1 - Math.exp(-elapsed / 110);
    if (pointer) {
      if (swell.force < 0.02) Object.assign(swell, pointer);
      swell.x += (pointer.x - swell.x) * pull;
      swell.y += (pointer.y - swell.y) * pull;
    }
    swell.force += (force - swell.force) * pull;
    const stirring = !arrived || Math.abs(force - swell.force) > 0.004 || (pointer && Math.hypot(pointer.x - swell.x, pointer.y - swell.y) > 0.5);
    draw(time);
    running = 0;
    if (onScreen && (stirring || at !== goal)) running = requestAnimationFrame(frame);
  }

  /** Where a file of the opening is right now: on its way down, or lifted by the pointer. */
  function opening(i: number, time: number): { up: number; lean: number } {
    const { x, y, w, z, thing } = scenes[0].boxes[i];
    if (!arrived) {
      // The bottom row first, and no row in one piece.
      const late = thing ? 70 * z! : ((scenes[0].walls[0].bottom - y) / height) * 2600 + ((i * 0.618034) % 1) * 160;
      const t = clamp((time - (thing ? thingsBegun || time : begun) - late) / (thing ? 760 : 520));
      const left = 1 - land(t);
      return { up: left * (y + w), lean: thing ? left * (z! % 2 ? 0.7 : -0.7) : 0 };
    }
    if (swell.force < 0.004) return { up: 0, lean: 0 };
    const reach = Math.min(width, height) * 0.11;
    const lift = swell.force * Math.exp(-((x - swell.x) ** 2 + (y - swell.y) ** 2) / (2 * reach ** 2));
    return { up: lift * reach * (thing ? 0.2 : 0.14), lean: thing ? lift * clamp((x - swell.x) / reach, -1, 1) * 0.16 : 0 };
  }

  function draw(time: number) {
    context.clearRect(0, 0, width, height);
    const index = Math.min(Math.floor(at), scenes.length - 1);
    const next = Math.min(index + 1, scenes.length - 1);
    const t = at - index;
    const from = scenes[index];
    const to = scenes[next];
    // The console's rows keep running past while its chapter is read.
    const drift = Math.max(0, scrollY - tops[0]) * 0.16;

    const wallsOut = index >= 6 ? 1 : clamp(1 - t * 1.6);
    const wallsIn = index >= 6 ? 0 : clamp(t * 1.6 - 0.6);
    drawWalls(from.walls, wallsOut, false);
    drawWalls(to.walls, wallsIn, false);

    const paleFrom = chapterGround[index] === 'pale' ? 1 : 0;
    const paleTo = chapterGround[next] === 'pale' ? 1 : 0;
    const flying = index === 6;
    const count = files.length;
    const names = index === 1 ? 1 - t * 2.4 : next === 1 ? t * 2.2 - 1.2 : 0;
    if (names > 0) {
      context.font = `${isPhone(width) ? 10 : 11}px ui-monospace, "SF Mono", Menlo, monospace`;
      context.textBaseline = 'middle';
      context.textAlign = 'left';
    }

    // A copy leaves the original where it was.
    if (index >= 6) {
      for (const i of tilesFirst) {
        const { x, y, w, h, r, alpha, thing } = scenes[6].boxes[i];
        if (!alpha) continue;
        if (thing) {
          drawThing(photo[i], x - w / 2, y - h / 2, w);
          continue;
        }
        context.fillStyle = onBlue[files[i].kind];
        context.beginPath();
        context.roundRect(x - w / 2, y - h / 2, w, h, r);
        context.fill();
      }
    }

    for (const i of tilesFirst) {
      const a = from.boxes[i];
      const b = to.boxes[i];
      if (a.alpha === 0 && b.alpha === 0) continue;
      const wait = (((i * 0.618034) % 1) * 0.55 + (i / count) * 0.45) * (flying ? 0.62 : 0.38);
      const u = smooth(clamp((t - wait) / (1 - (flying ? 0.62 : 0.38))));
      const v = 1 - u;
      const { up, lean } = index ? { up: 0, lean: 0 } : opening(i, time);
      const ay = a.y - up - (index === 1 ? drift : 0);
      const by = b.y - (next === 1 && index !== 1 ? drift : 0);
      const w = a.w * v + b.w * u;
      const h = a.h * v + b.h * u;
      const alpha = a.alpha * v + b.alpha * u;
      const x = a.x * v + b.x * u;
      const y = ay * v + by * u - (flying ? Math.sin(Math.PI * u) * height * (0.13 + ((i * 7) % 11) * 0.012) : 0);
      if (alpha < 0.01 || x + w < -60 || x - w > width + 60 || y + h < -60 || y - h > height + 60) continue;
      const angle = (a.angle + lean) * v + b.angle * u + (flying ? Math.sin(Math.PI * u) * (a.thing ? 0.5 : 1.2) : 0);
      const r = a.r * v + b.r * u;
      // A thing turns into its file's tile on the way, once it's small.
      const standing = clamp(((a.thing ? v : 0) + (b.thing ? u : 0) - 0.18) / 0.14);
      context.globalAlpha = alpha * (1 - standing);
      const upright = Math.abs(angle) < 0.001;
      if (!upright) {
        context.save();
        context.translate(x, y);
        context.rotate(angle);
      }
      const left = upright ? x - w / 2 : -w / 2;
      const top = upright ? y - h / 2 : -h / 2;
      const file = files[i];
      if (standing > 0) {
        context.globalAlpha = alpha * standing;
        drawThing(photo[i], left, top, w);
        context.globalAlpha = alpha * (1 - standing);
      }
      if (standing === 1) {
        // Nothing of the tile is left to draw.
      } else if (file.hidden) drawHidden(left, top, w, h, r);
      else if (photo[i] >= 0 && w > 9 && h > 9 && small.complete && small.naturalWidth) {
        drawPhoto(photo[i], left, top, w, h, r);
        if (file.kind === 'video' && w > 60) drawPlay(left + w / 2, top + h / 2, Math.min(w, h) * 0.13);
      } else {
        const [blue, pale] = both[file.kind];
        const p = paleFrom * v + paleTo * u;
        // Neighbours differ a little, or a folder of videos would be one slab.
        const lift = 1 + (((i * 0.618034) % 1) - 0.5) * 0.17 * p;
        context.fillStyle = `rgb(${blue.map((value, c) => Math.round((value + (pale[c] - value) * p) * lift)).join()})`;
        context.beginPath();
        if (w < 3 || h < 3) context.rect(left, top, w, h);
        else context.roundRect(left, top, w, h, r);
        context.fill();
      }
      if (!upright) context.restore();
      if (names > 0) {
        context.globalAlpha = clamp(names) * 0.82;
        context.fillStyle = '#fff';
        context.fillText(file.key, x + w / 2 + 8, y);
      }
    }
    context.globalAlpha = 1;
    drawWalls(from.walls, wallsOut, true);
    drawWalls(to.walls, wallsIn, true);
    drawLabels(from, flying ? 1 : 1 - t * 3);
    if (!flying) drawLabels(to, t * 3 - 2);
    fadeUnderWords();
  }

  /** Words cross the tiles on their way in and out: there the tiles fade, and the chapter's own ground shows. */
  function fadeUnderWords() {
    const origin = canvas.getBoundingClientRect().top;
    context.globalCompositeOperation = 'destination-out';
    for (const element of words) {
      const box = element.getBoundingClientRect();
      const top = box.top - origin - fadeAbove;
      const tall = box.height + fadeAbove + fadeBelow;
      if (top + tall < 0 || top > height) continue;
      // Words on a phone have the whole width. Elsewhere pictures start at 40% of the page, and the fade ends there.
      const side = element.matches('.high, .centre') ? 48 : clamp(width * 0.4 - box.right, 6, 48);
      const [left, wide] = isPhone(width) ? [0, width] : [box.left - side, box.width + side * 2];
      if (!masks.has(element)) masks.set(element, softMask(wide, tall, isPhone(width) ? 0 : side));
      context.drawImage(masks.get(element)!, left, top, wide, tall);
    }
    context.globalCompositeOperation = 'source-over';
  }

  function drawPhoto(index: number, x: number, y: number, w: number, h: number, r: number) {
    const picture = large[index];
    const sharp = w * h > 7000 && picture?.complete && picture.naturalWidth > 0;
    const side = small.naturalHeight;
    const source = sharp ? { x: 0, y: 0, w: picture.naturalWidth, h: picture.naturalHeight } : { x: index * side, y: 0, w: side, h: side };
    const zoom = Math.min(source.w / w, source.h / h);
    context.save();
    context.beginPath();
    context.roundRect(x, y, w, h, r);
    context.clip();
    context.drawImage(sharp ? picture : small, source.x + (source.w - w * zoom) / 2, source.y + (source.h - h * zoom) / 2, w * zoom, h * zoom, x, y, w, h);
    context.restore();
  }

  function drawThing(index: number, x: number, y: number, side: number) {
    const cell = things.naturalHeight;
    if (things.complete && cell) context.drawImage(things, index * cell, 0, cell, cell, x, y, side, side);
  }

  function drawPlay(x: number, y: number, size: number) {
    context.fillStyle = 'rgb(255 255 255 / 0.94)';
    context.beginPath();
    context.arc(x, y, size * 1.5, 0, 7);
    context.fill();
    context.fillStyle = '#08215a';
    context.beginPath();
    context.moveTo(x - size * 0.45, y - size * 0.7);
    context.lineTo(x + size * 0.8, y);
    context.lineTo(x - size * 0.45, y + size * 0.7);
    context.fill();
  }

  function drawHidden(x: number, y: number, w: number, h: number, r: number) {
    context.fillStyle = `${hiddenColor}26`;
    context.strokeStyle = hiddenColor;
    context.lineWidth = 1.5;
    context.setLineDash(w > 40 && h > 40 ? [7, 5] : [3, 2]);
    context.beginPath();
    context.roundRect(x + 1, y + 1, Math.max(1, w - 2), Math.max(1, h - 2), r);
    context.fill();
    context.stroke();
    context.setLineDash([]);
  }

  /** The icon's glass bucket. `front` is what lies over the files in it. */
  function drawWalls(all: Walls[], alpha: number, front: boolean) {
    if (alpha <= 0.01) return;
    context.globalAlpha = alpha;
    for (const wall of all) {
      const { x, width: inner, top, bottom, band } = wall;
      if (front) {
        // Light running down the inside of the glass.
        const radius = inner / 2 - band * 0.9;
        context.lineCap = 'round';
        context.lineWidth = band * 0.3;
        context.strokeStyle = 'rgb(255 255 255 / 0.42)';
        context.beginPath();
        context.arc(x, bottom - inner / 2, radius, Math.PI * 0.72, Math.PI * 0.93);
        context.stroke();
        continue;
      }
      const glass = context.createLinearGradient(0, Math.max(0, top), 0, bottom);
      // Clear behind the headline, so its contrast holds.
      glass.addColorStop(0.5, 'rgb(255 255 255 / 0)');
      glass.addColorStop(1, 'rgb(255 255 255 / 0.3)');
      context.fillStyle = glass;
      context.fill(new Path2D(bucketPath(wall)));
      context.lineWidth = band;
      context.strokeStyle = 'rgb(255 255 255 / 0.36)';
      context.stroke(new Path2D(bucketPath(wall, band / 2)));
      context.lineWidth = Math.max(1, band * 0.12);
      context.strokeStyle = 'rgb(255 255 255 / 0.85)';
      context.stroke(new Path2D(bucketPath(wall, band)));
    }
    context.globalAlpha = 1;
  }

  function drawLabels({ labels }: Scene, alpha: number) {
    if (alpha <= 0.01) return;
    context.globalAlpha = clamp(alpha);
    context.textBaseline = 'alphabetic';
    for (const { x, y, title, detail, align, size, tag } of labels) {
      context.textAlign = align;
      context.font = `800 ${size}px "Funnel Display", system-ui, sans-serif`;
      if (tag) {
        context.fillStyle = '#08215a';
        context.beginPath();
        context.roundRect(x, y, context.measureText(title).width + size * 1.4, size * 1.9, [0, 0, size * 0.8, size * 0.8]);
        context.fill();
      }
      context.fillStyle = '#fff';
      context.fillText(title, tag ? x + size * 0.7 : x, tag ? y + size * 1.24 : y + size * 0.6);
      if (!detail) continue;
      context.font = `500 ${Math.max(10, size * 0.72)}px system-ui, sans-serif`;
      context.fillText(detail, x, y + size * 0.6 + Math.max(13, size * 1.1));
    }
    context.globalAlpha = 1;
  }

  new ResizeObserver(resize).observe(canvas);
  // Fonts and late images move the chapters.
  new ResizeObserver(() => scenes.length && measure()).observe(document.body);
  new IntersectionObserver(([entry]) => {
    onScreen = entry.isIntersecting;
    wake();
  }).observe(canvas);
  addEventListener('scroll', wake, { passive: true });
  still.addEventListener('change', wake);
  document.fonts.load('800 20px "Funnel Display"').then(wake);
  if (matchMedia('(hover: hover)').matches) {
    canvas.closest<HTMLElement>('.story')!.addEventListener('pointermove', ({ clientX, clientY }) => {
      if (still.matches || at >= 1) return;
      pointer = { x: clientX, y: clientY - canvas.getBoundingClientRect().top };
      wake();
    }, { passive: true });
    document.documentElement.addEventListener('pointerleave', () => {
      pointer = undefined;
      wake();
    });
  }
}
