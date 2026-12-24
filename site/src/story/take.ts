// The opening take. One light, one bucket, one window: scrolling closes the light on the bucket until only keys are
// left, moves it from one key's thing to the next, opens it again and sends the things to their thumbnails.

export interface Thing {
  name: string;
  /** The square it is cut out in, as parts of the bucket's picture. */
  x: number;
  y: number;
  side: number;
  /** Its place in the sheet of things at rest. */
  rest: number;
  /** Its row in the sheet of turning things, or -1 when it looks the same from every side. */
  row: number;
}
interface Cells {
  columns: number[];
  rows: number[];
  w: number;
  h: number;
}
interface Data {
  things: Thing[];
  cells: Record<'wide' | 'narrow', Cells>;
  atlas: string;
  turning: string;
  turningSmall: string;
}
interface Spot {
  x: number;
  y: number;
}

/** When things happen, in screens scrolled. At `swap` the picture becomes a bucket and things that can move. */
const cue = { closing: [0.04, 0.62], keys: [0.6, 1.42], opening: [1.44, 1.92], swap: 1.88, flight: 1.9, sink: [2.09, 2.48], rise: [2.07, 2.54], done: 2.96 } as const;
/** What the light stops at: far apart, and down the list. */
const stops = ['arches', 'chair', 'lamp-night', 'set-walk'];
const [restSide, restColumns, turnSide, turns] = [360, 7, 240, 16];

const clamp = (value: number, low = 0, high = 1) => Math.min(high, Math.max(low, value));
const between = (value: number, from: number, to: number) => clamp((value - from) / (to - from));
const smooth = (t: number) => t * t * (3 - 2 * t);
const settle = (t: number) => 1 - (1 - t) ** 3;
const mix = (a: number, b: number, t: number) => a + (b - a) * t;
/** Down with gravity, one small bounce, still. From 0 to 1. */
const land = (t: number) => (t < 0.62 ? (t / 0.62) ** 2 : 1 - 0.055 * Math.sin(((t - 0.62) / 0.38) * Math.PI));

export function direct(take: HTMLElement, { things, cells, atlas, turning, turningSmall }: Data) {
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
  // The page has three plain shots then.
  if (calm.matches) return;
  const find = <T extends HTMLElement>(selector: string) => take.querySelector<T>(selector)!;
  const [stage, light, lens, canvas, frame, pane] = ['.stage', '.light', '.lens', 'canvas', '.window', '.pane'].map((selector) => find(selector));
  const [lit, alone] = ['.set.lit', '.set.alone'].map((selector) => find(selector));
  const sets = [...take.querySelectorAll<HTMLElement>('.set')];
  const words = [...take.querySelectorAll<HTMLElement>('.words')];
  const [title, more] = ['.three h2', '.three .lede'].map((selector) => find(selector));
  const wipes = [...take.querySelectorAll<HTMLElement>('.wipe')];
  const names = [...take.querySelectorAll<HTMLElement>('.names li')];
  const list = find('.names');
  const order = names.map((name) => things.findIndex((thing) => thing.name === name.dataset.thing));
  const visits = stops.map((stop) => names.findIndex((name) => name.dataset.thing === stop));
  /** When each thing leaves the bucket, as its place in the queue. */
  const queue = things.map((_, index) => index).sort((a, b) => (order.indexOf(a) % 3) - (order.indexOf(b) % 3) || order.indexOf(b) - order.indexOf(a));
  const turnOf = things.map((_, index) => queue.indexOf(index));
  const paint = (canvas as HTMLCanvasElement).getContext('2d')!;

  let [width, height, top] = [0, 0, 0];
  let set = { x: 0, y: 0, side: 1 };
  /** How far the bucket moves up for the second shot, where a phone has fewer words. */
  let lift = { y: 0, scale: 1 };
  let landing: { x: number; y: number; size: number; cell?: HTMLElement }[] = [];
  let covers: HTMLElement[] = [];
  /** Where the last shot's heading ends: the window starts there and nothing flies higher. */
  let roof = 0;
  /** How wide the edge between two lines is. */
  let soft = 0;
  let [at, last, running, onScreen] = [-1, 0, 0, true];
  const beam = { x: 0, y: 0 };
  let pointer: Spot | undefined;
  let pointed = -1;
  let begun = 0;
  let arrived = false;

  const wake = () => {
    if (!running && onScreen && width) {
      last = 0;
      running = requestAnimationFrame(tick);
    }
  };
  // Bitmaps, not images: an image this size is decoded when it is first drawn, which stops the scroll for a moment.
  const sheet = async (address: string) => createImageBitmap(await (await fetch(address)).blob());
  let [resting, spinning]: (ImageBitmap | undefined)[] = [];
  let asked = false;
  sheet(atlas).then((bitmap) => ((resting = bitmap), wake()), () => ((arrived = true), wake()));

  function measure() {
    const box = stage.getBoundingClientRect();
    if (!box.width) return;
    // A phone's toolbar comes and goes: that isn't a new layout.
    if (box.width !== width || Math.abs(box.height - height) > 120) {
      [width, height] = [box.width, box.height];
      const scale = Math.min(devicePixelRatio || 1, 2);
      Object.assign(canvas, { width: Math.round(width * scale), height: Math.round(height * scale) });
      paint.setTransform(scale, 0, 0, scale, 0, 0);
      soft = parseFloat(getComputedStyle(wipes[0]).getPropertyValue('--soft'));
      const one = sets[0];
      set = { x: one.offsetLeft, y: one.offsetTop, side: one.offsetWidth };
      const free = words[1].offsetHeight + words[1].offsetTop;
      const portrait = height > width;
      const scaled = portrait ? Math.min(1, (height - free - 24) / (set.side * 0.73)) : 1.05;
      // The handle starts 13.5% below the picture's top.
      lift = { scale: scaled, y: portrait ? free + (height - free - set.side * 0.72 * scaled) * 0.45 - set.side * 0.135 * scaled : set.y - set.side * 0.03 };
      if (!beam.x) Object.assign(beam, spot(order[visits[0]], 1));
      place();
    }
    top = take.getBoundingClientRect().top + scrollY;
    if (scrollY > top + height * 0.2) arrived = true;
    wake();
  }

  /** Where each thing goes: its thumbnail, or further down the folder than the window shows. */
  function place() {
    if (!frame.offsetWidth) return;
    // Upright, the text comes after the window, not before it.
    roof = height > width ? title.offsetTop + title.offsetHeight : words[2].offsetHeight;
    frame.style.top = `${roof}px`;
    more.style.setProperty('--window', `${frame.offsetHeight}px`);
    const box = { x: frame.offsetLeft, y: frame.offsetTop, w: pane.offsetWidth, h: pane.offsetHeight };
    const { columns, rows, w, h } = cells[box.w / box.h < 1.3 ? 'narrow' : 'wide'];
    covers.forEach((cover) => cover.remove());
    covers = [];
    landing = things.map(({ name }) => {
      const index = order.indexOf(things.findIndex((thing) => thing.name === name));
      const [column, row] = [index % 3, Math.floor(index / 3)];
      const step = rows[1] - rows[0];
      const y = rows[row] ?? rows[0] + step * row;
      const spot = { x: box.x + (columns[column] + w / 2) * box.w, y: box.y + (y + h / 2) * box.h, size: h * box.h };
      // Without the sheet of turning things nothing flies, and the thumbnails are just there.
      if (row >= rows.length || !spinning) return spot;
      const cell = Object.assign(document.createElement('i'), { className: 'cell' });
      cell.style.cssText = `left:${columns[column] * 100}%;top:${y * 100}%;width:${w * 100}%;height:${h * 100}%`;
      pane.append(cell);
      covers.push(cell);
      return { ...spot, cell };
    });
  }

  /** The bucket's picture in a shot between the first (0) and the second (1). */
  const camera = (shot: number, sink = 0) => {
    const scale = mix(1, lift.scale, shot);
    const x = set.x + (set.side * (1 - scale)) / 2;
    return { x, y: mix(set.y, lift.y, shot) + sink, side: set.side * scale };
  };
  const spot = (index: number, shot: number): Spot => {
    const { x, y, side } = camera(shot);
    const thing = things[index];
    return { x: x + (thing.x + thing.side / 2) * side, y: y + (thing.y + thing.side * 0.52) * side };
  };

  function tick(time: number) {
    running = 0;
    const elapsed = last ? Math.min(50, time - last) : 16.7;
    last = time;
    const goal = clamp((scrollY - top) / height, 0, cue.done + 0.2);
    at = at < 0 ? goal : mix(at, goal, 1 - Math.exp(-elapsed / 85));
    if (Math.abs(goal - at) < 0.0004) at = goal;
    if (at > 0.02 && !asked) {
      asked = true;
      sheet(height > width ? turningSmall : turning).then((bitmap) => ((spinning = bitmap), place(), wake()), () => {});
      frame.style.display = 'block';
      const image = frame.querySelector('img')!;
      image.loading = 'eager';
      if (image.complete) place();
      else image.addEventListener('load', () => (place(), wake()), { once: true });
      place();
    }
    const moving = draw(at, time, elapsed);
    if (onScreen && (moving || at !== goal)) running = requestAnimationFrame(tick);
  }

  function draw(p: number, time: number, elapsed: number): boolean {
    let moving = false;
    // Upright, the bucket stands under the words: it waits until the dark has reached them.
    const shot = smooth(height > width ? between(p, 0.4, 0.8) : between(p, 0.2, 0.75));
    const sinking = between(p, ...cue.sink) ** 2;
    const view = camera(shot, sinking * height);
    for (const one of sets) one.style.transform = `translate(${view.x - set.x}px,${view.y - set.y}px) scale(${view.side / set.side})`;

    // The light
    const visit = clamp(Math.floor(between(p, ...cue.keys) * visits.length), 0, visits.length - 1);
    const current = pointed >= 0 ? pointed : visits[visit];
    /** Where the light ends on the side of the words. */
    let edge = -Infinity;
    const upright = height > width;
    const dark = p > cue.closing[0] && p < cue.opening[1];
    light.classList.toggle('iris', dark);
    if (dark) {
      const target = pointer ?? spot(order[current], shot);
      const pull = 1 - Math.exp(-elapsed / 130);
      beam.x = mix(beam.x, target.x, pull);
      beam.y = mix(beam.y, target.y, pull);
      moving ||= Math.hypot(beam.x - target.x, beam.y - target.y) > 0.4;
      const wide = Math.hypot(Math.max(beam.x, width - beam.x), Math.max(beam.y, height - beam.y)) / 0.56;
      const small = things[order[current]].side * view.side * 0.86;
      const open = p < cue.keys[1] ? 1 - smooth(between(p, ...cue.closing)) : smooth(between(p, ...cue.opening));
      // Even steps of a factor, not of pixels: that's how an opening light looks steady.
      const reach = small * (wide / small) ** open;
      const scale = reach / 500;
      edge = open === 0 ? Infinity : (upright ? beam.y : beam.x) - reach * 0.74;
      light.style.transform = `translate(${beam.x - reach}px,${beam.y - reach}px) scale(${scale})`;
      Object.assign(lens.style, { width: `${width}px`, height: `${height}px`, transform: `scale(${1 / scale}) translate(${reach - beam.x}px,${reach - beam.y}px)` });
    } else if (light.style.transform) {
      light.style.transform = '';
      Object.assign(lens.style, { width: '', height: '', transform: '' });
    }
    list.style.setProperty('--at', String(current));
    names.forEach((name, index) => name.toggleAttribute('data-on', index === current && p > cue.closing[1] - 0.12));

    // The words, handed over where the light ends
    const span = upright ? height : width;
    const [closing, opening] = [p <= cue.keys[0], p >= cue.opening[0]];
    // The light rises with the bucket, and must not bring the first words back.
    const rest = upright ? span * between(p, 0.38, 0.5) : 0;
    const fronts = [closing ? edge - soft * 0.4 + rest : Infinity, closing || opening ? edge - soft : Infinity, opening ? edge - soft * 0.4 : Infinity];
    wipes.forEach((wipe, index) => {
      // The second shot is seen before the front, the others behind it.
      const front = clamp(fronts[index], -soft, span);
      const seen = index === 1 ? front > 0 : front < span;
      // Whole pixels: Safari leaves a bright line where a mask starts between two.
      const by = Math.round(index === 1 ? front - span : front);
      const axis = upright ? 'Y' : 'X';
      wipe.style.visibility = seen ? 'visible' : 'hidden';
      wipe.style.transform = `translate${axis}(${by}px)`;
      words[index].style.transform = `translate${axis}(${-by}px)`;
      words[index].style.pointerEvents = seen && (index === 1 ? front > span * 0.4 : front < span * 0.1) ? 'auto' : 'none';
    });
    // It stands where the bucket was, so it waits until that's empty and gone.
    more.style.opacity = String(smooth(between(p, cue.done - 0.12, cue.done + 0.02)));

    // The window
    const risen = settle(between(p, ...cue.rise));
    if (roof) frame.style.transform = `translateY(${(1 - risen) * (height - roof + 40)}px)`;

    // The things
    paint.clearRect(0, 0, width, height);
    const loose = p > cue.swap && !!resting && !!spinning && landing.length > 0;
    if (!arrived) moving = fall(view, time) || moving;
    // The paper behind the bucket fades last, so the change from one picture to the other can't be seen.
    lens.style.setProperty('--paper', loose ? String(1 - between(p, cue.swap, cue.swap + 0.1)) : '1');
    lit.style.opacity = arrived ? '1' : '0';
    alone.style.visibility = loose ? 'visible' : '';
    if (loose) fly(p, view);
    return moving;
  }

  const stamp = (thing: Thing, turn: number, x: number, y: number, size: number, alpha = 1, lean = 0, squash = 0) => {
    const turned = turn && thing.row >= 0;
    const [picture, cell, column, row] = turned
      ? [spinning!, turnSide, turn, thing.row]
      : [resting!, restSide, thing.rest % restColumns, Math.floor(thing.rest / restColumns)];
    const ratio = picture.width / (turned ? turnSide * turns : restSide * restColumns);
    paint.globalAlpha = alpha;
    paint.save();
    paint.translate(x, y);
    paint.rotate(lean);
    paint.scale(1 + squash * 0.5, 1 - squash);
    paint.drawImage(picture, column * cell * ratio, row * cell * ratio, cell * ratio, cell * ratio, -size / 2, -size / 2, size, size);
    paint.restore();
  };

  /** The first thing the page does: everything drops into the bucket, back row first. */
  function fall(view: { x: number; y: number; side: number }, time: number): boolean {
    if (!resting) return false;
    begun ||= time + 120;
    let falling = false;
    for (const [index, thing] of things.entries()) {
      const t = clamp((time - begun - index * 75) / 640);
      falling ||= t < 1;
      const size = thing.side * view.side;
      const y = view.y + (thing.y + thing.side / 2) * view.side;
      const press = t > 0.62 && t < 1 ? Math.sin(((t - 0.62) / 0.38) * Math.PI * 2) * 0.05 : 0;
      stamp(thing, 0, view.x + (thing.x + thing.side / 2) * view.side, y - (1 - land(t)) * (y + size), size, 1, 0, Math.max(0, press));
    }
    if (!falling) {
      arrived = true;
      lit.style.transition = 'opacity 0.35s';
      lit.ontransitionend = () => (lit.style.transition = '', wake());
    }
    return true;
  }

  function fly(p: number, view: { x: number; y: number; side: number }) {
    // All of them are out before the bucket goes, and it is gone before the first one lands.
    for (const [index, thing] of things.entries()) {
      const { x, y, size, cell } = landing[index];
      const start = cue.flight + turnOf[index] * 0.024;
      const t = between(p, start, start + 0.74);
      const u = smooth(t);
      const from = { x: view.x + (thing.x + thing.side / 2) * view.side, y: view.y + (thing.y + thing.side / 2) * view.side, size: thing.side * view.side };
      const wide = mix(from.size, size * 1.05, u);
      const lifted = mix(from.y, y, u) - Math.sin(Math.PI * t) * height * (0.2 + (index % 4) * 0.03);
      const gone = cell ? between(t, 0.86, 1) : between(t, 0.72, 0.95);
      if (cell) cell.style.opacity = String(1 - smooth(gone));
      if (gone === 1) continue;
      const turn = thing.row < 0 ? 0 : Math.round(smooth(between(t, 0.05, 0.9)) * turns) % turns;
      // Never up into the words.
      stamp(thing, turn, mix(from.x, x, u), Math.max(lifted, Math.min(roof + wide * 0.52, mix(from.y, y, u))), wide, 1 - gone, Math.sin(Math.PI * t) * (index % 2 ? 0.2 : -0.2));
    }
  }

  new ResizeObserver(measure).observe(stage);
  new IntersectionObserver(([entry]) => {
    onScreen = entry.isIntersecting;
    wake();
  }).observe(stage);
  addEventListener('scroll', wake, { passive: true });
  document.fonts.ready.then(() => {
    place();
    wake();
  });

  if (matchMedia('(hover: hover)').matches) {
    // In the dark the light follows the pointer, over the bucket and over the list of keys.
    stage.addEventListener('pointermove', (event) => {
      const inDark = at > cue.closing[1] && at < cue.opening[0];
      const name = inDark ? (event.target as Element).closest<HTMLElement>('.names li') : null;
      const y = event.clientY - stage.getBoundingClientRect().top;
      const view = camera(1);
      const [u, v] = [(event.clientX - view.x) / view.side, (y - view.y) / view.side];
      pointer = inDark && !name && u > 0.2 && u < 0.8 && v > 0.13 && v < 0.86 ? { x: event.clientX, y } : undefined;
      if (name) pointed = names.indexOf(name);
      else if (pointer) {
        const near = things.map((thing) => Math.hypot(thing.x + thing.side / 2 - u, thing.y + thing.side / 2 - v));
        pointed = order.indexOf(near.indexOf(Math.min(...near)));
      } else pointed = -1;
      wake();
    }, { passive: true });
    stage.addEventListener('pointerleave', () => {
      [pointer, pointed] = [undefined, -1];
      wake();
    });
  }
  // Tab reaches links that have scrolled out of the light: bring their shot back.
  words.forEach((block, index) =>
    block.addEventListener('focusin', () => {
      if (block.style.pointerEvents === 'none') scrollTo({ top: top + [0, 1, cue.done][index] * height });
    }),
  );
}
