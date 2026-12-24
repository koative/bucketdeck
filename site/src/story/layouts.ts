// Where every file of the sample bucket sits in each chapter. Pure, so the canvas in the browser and the pictures
// drawn while building share it. Boxes are centred on x and y.
import type { Stored } from './bucket';

export interface Box {
  x: number;
  y: number;
  w: number;
  h: number;
  /** Corner radius. */
  r: number;
  alpha: number;
  angle: number;
  /** Shown as the thing in the picture, standing on its own, instead of as a tile. */
  thing?: boolean;
  /** Among things, the higher one is in front. */
  z?: number;
}
/** A bucket's walls: the cavity's centre, its inner width, and where it starts and ends. */
export interface Walls {
  x: number;
  width: number;
  top: number;
  bottom: number;
  band: number;
}
export interface Label {
  x: number;
  y: number;
  title: string;
  detail?: string;
  align: 'left' | 'center';
  size: number;
  /** On a tag hanging from y, for names that lie over tiles. */
  tag?: boolean;
}
export interface Scene {
  boxes: Box[];
  walls: Walls[];
  labels: Label[];
}
interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

const gone = (box: Box, down: number): Box => ({ ...box, y: box.y + down, alpha: 0 });
const box = (x: number, y: number, w: number, h = w, r = Math.min(w, h) * 0.22): Box => ({ x, y, w, h, r, alpha: 1, angle: 0 });
export const gigabytes = (bytes: number) =>
  bytes >= 1e9 ? `${+(bytes / 1e9).toFixed(bytes >= 1e11 ? 0 : 1)} GB` : bytes >= 1e6 ? `${Math.round(bytes / 1e6)} MB` : `${bytes} bytes`;
export const folderOf = (key: string) => key.slice(0, key.indexOf('/'));
export const isPhone = (w: number) => w < 735;

/** Folders by size, largest first, as the app lists them. */
export function folders(files: Stored[]) {
  const all = new Map<string, { name: string; bytes: number; files: number[] }>();
  files.forEach((file, index) => {
    if (file.hidden) return;
    const name = folderOf(file.key);
    const folder = all.get(name) ?? { name, bytes: 0, files: [] };
    folder.bytes += file.bytes;
    folder.files.push(index);
    all.set(name, folder);
  });
  return [...all.values()].sort((a, b) => b.bytes - a.bytes);
}

/** The opening bucket, as wide as the page. */
export function openingWalls(w: number, h: number): Walls {
  const outer = Math.min(w * (isPhone(w) ? 1 : 0.96), h * 1.72);
  const band = outer * 0.026;
  return { x: w / 2, width: outer - band * 2, top: -60, bottom: h - 22 - band, band };
}

/** What a picture is called without its campaign and its ending: `radio` for `…/aw26-radio.jpg`. */
export const thingOf = (key: string) => key.slice(key.lastIndexOf('/') + 6, key.lastIndexOf('.'));

/** The campaign's things, back to front, as they stand on the other files: across from the middle, size, and how far up. */
type Stand = { wide: number; high: number; things: [thing: string, x: number, side: number, up: number][] };
const row: Stand = {
  wide: 10, high: 2.45, things: [
    ['hero', -3.45, 1.8, 0], ['lamp', -2.15, 2.05, 0], ['arches', -0.65, 2.35, 0], ['vases', 0.95, 1.95, 0], ['speaker', 2.15, 2.1, 0], ['lamp-night', 3.35, 2.05, 0], ['glass', 4.3, 1.4, 0],
    ['glass-turn', -4.2, 1.3, -0.1], ['chair', -2.95, 1.45, -0.1], ['radio', -1.5, 1.5, -0.1], ['headphones', 0.1, 1.45, -0.1], ['flat-lay', 1.4, 1.35, -0.1], ['set-walk', 2.75, 1.45, -0.1], ['swatches', 4.1, 1.35, -0.1],
  ],
};
const group: Stand = {
  wide: 6.4, high: 3.95, things: [
    ['lamp', -1.75, 2.0, 1.55], ['arches', 0, 2.3, 1.5], ['lamp-night', 1.75, 2.0, 1.5],
    ['hero', -2.3, 1.6, 0.8], ['speaker', -1.0, 1.75, 0.8], ['vases', 0.75, 1.75, 0.8], ['flat-lay', 2.05, 1.6, 0.8], ['glass', 2.5, 1.2, 0.4],
    ['glass-turn', -2.55, 1.15, 0], ['radio', -1.35, 1.45, 0], ['headphones', 0.1, 1.4, 0], ['set-walk', 1.45, 1.4, 0], ['swatches', 2.5, 1.2, -0.05], ['chair', -0.65, 1.1, -0.15],
  ],
};

/** The icon's bucket `grow` outside a cavity: flat on top with round shoulders, a half circle below. */
export function bucketPath({ x, width, top, bottom }: Walls, grow = 0): string {
  const n = (value: number) => +value.toFixed(1);
  const r = width / 2 + grow;
  const centre = bottom - width / 2;
  const high = top - grow;
  const c = Math.min(r * 0.18, Math.max(0, centre - high));
  return `M${n(x - r)},${n(high + c)}Q${n(x - r)},${n(high)} ${n(x - r + c)},${n(high)}H${n(x + r - c)}Q${n(x + r)},${n(high)} ${n(x + r)},${n(high + c)}V${n(centre)}A${n(r)},${n(r)} 0 0 1 ${n(x - r)},${n(centre)}Z`;
}

/** Fills a bucket from the bottom with equal tiles and returns where they are, the top of the pile and how full its last row is. */
function fill(count: number, walls: Walls, tile: number): { spots: [number, number][]; top: number; full: number } {
  const radius = walls.width / 2;
  const centre = walls.bottom - radius;
  const spots: [number, number][] = [];
  let y = walls.bottom - tile * 0.75;
  let full = 1;
  while (spots.length < count) {
    const low = y + tile / 2;
    const half = low > centre ? Math.sqrt(Math.max(0, radius ** 2 - (low - centre) ** 2)) : radius;
    // Every row has an odd number of tiles, so they stand in columns.
    const most = Math.floor((half * 2 - tile * 0.3) / tile);
    const odd = Math.max(1, most - 1 + (most % 2));
    const row = Math.min(odd, count - spots.length);
    full = row / odd;
    for (let i = 0; i < row; i++) spots.push([walls.x + (i - (row - 1) / 2) * tile, y]);
    y -= tile;
  }
  return { spots, top: y + tile / 2, full };
}

/** Squarified treemap: rectangles for `values` (largest first), each as close to a square as it gets. */
export function treemap(values: number[], area: Rect): Rect[] {
  const total = values.reduce((sum, value) => sum + value, 0);
  const scale = (area.w * area.h) / total;
  const out: Rect[] = [];
  let { x, y, w, h } = area;
  let start = 0;
  while (start < values.length) {
    const side = Math.max(1e-6, Math.min(w, h));
    let row = 0;
    let end = start;
    let worst = Infinity;
    while (end < values.length) {
      const next = row + values[end] * scale;
      const depth = next / side;
      const ratios = [values[start], values[end]].map((value) => (value * scale) / depth);
      const candidate = Math.max(...ratios.map((length) => Math.max(depth / length, length / depth)));
      if (candidate > worst) break;
      worst = candidate;
      row = next;
      end++;
    }
    const depth = row / side;
    let along = 0;
    for (; start < end; start++) {
      const length = (values[start] * scale) / depth;
      out.push(w >= h ? { x, y: y + along, w: depth, h: length } : { x: x + along, y, w: length, h: depth });
      along += length;
    }
    if (w >= h) (x += depth), (w -= depth);
    else (y += depth), (h -= depth);
  }
  return out;
}

const tileFrom = ({ x, y, w, h }: Rect, gap: number): Box => {
  const width = Math.max(w * 0.6, w - gap);
  const height = Math.max(h * 0.6, h - gap);
  return box(x + w / 2, y + h / 2, width, height, Math.min(5, width * 0.18, height * 0.18));
};

/** `clear` is where the words of the opening end. */
export function layouts(files: Stored[], photos: Set<number>, w: number, h: number, clear = h * 0.56): Scene[] {
  const phone = isPhone(w);
  const gutter = phone ? 18 : Math.max(32, (w - 1360) / 2);
  const all = folders(files);
  const order = files.map((_, index) => index).filter((index) => !files[index].hidden);
  const byKey = [...order].sort((a, b) => (files[a].key < files[b].key ? -1 : 1));
  const empty = (): Box[] => files.map(() => box(w / 2, h * 1.2, 6));

  // Films at the bottom, photographs on top, and what the campaign's pictures show standing on them.
  const rank = { video: 0, audio: 1, archive: 2, other: 3, document: 4, image: 5 };
  const bed = order.filter((index) => !photos.has(index)).sort((a, b) => rank[files[a].kind] - rank[files[b].kind] || a - b);
  const things = new Map([...photos].map((index) => [thingOf(files[index].key), index]));
  /** Fills a bucket: tiles no deeper than `deep`, then the things, as large as the bucket and the words above it allow. */
  const pack = (boxes: Box[], walls: Walls, deep: number, above: number) => {
    let tile = walls.width / 8;
    while (walls.bottom - fill(bed.length, walls, tile).top > deep) tile *= 0.985;
    // A little smaller if that ends in a full row: the things stand on it.
    let best = tile;
    for (let size = tile; size > tile * 0.86; size *= 0.995) if (fill(bed.length, walls, size).full > fill(bed.length, walls, best).full + 0.02) best = size;
    const { spots, top } = fill(bed.length, walls, best);
    bed.forEach((file, i) => (boxes[file] = box(...spots[i], best * 0.86)));
    const radius = walls.width / 2;
    const across = 2 * Math.sqrt(radius ** 2 - Math.max(0, top - walls.bottom + radius) ** 2);
    const unit = ({ wide, high }: Stand) => Math.min(across / wide, (top - above) / high);
    // One long row where there's width, a group where there's height.
    const stand = unit(group) * group.wide > unit(row) * row.wide * 0.8 ? group : row;
    for (const [z, [thing, x, side, up]] of stand.things.entries()) {
      const file = things.get(thing);
      if (file !== undefined) boxes[file] = { ...box(walls.x + x * unit(stand), top - (up + side / 2) * unit(stand), side * unit(stand)), thing: true, z };
    }
  };
  const opening: Scene = { boxes: empty(), walls: [openingWalls(w, h)], labels: [] };
  const { bottom: floor } = opening.walls[0];
  pack(opening.boxes, opening.walls[0], Math.min(h * (phone ? 0.11 : 0.16), (floor - clear) * 0.4), clear + 20);

  // The console: one key after the other, running off the page.
  const keys: Scene = { boxes: empty(), walls: [], labels: [] };
  const line = phone ? 14 : 16;
  const left = phone ? gutter : w * 0.43;
  const first = phone ? h * 0.42 : -line * 6;
  const perColumn = Math.ceil((h - first) / line) + 14;
  byKey.forEach((index, position) => {
    const column = Math.floor(position / perColumn);
    keys.boxes[index] = box(left + column * (phone ? 300 : 390) + 4, first + (position % perColumn) * line, phone ? 6 : 7);
  });

  // One bucket for each folder, every file the same size. A bucket is as wide as its files need, so they all look full.
  const shelves: Scene = { boxes: empty(), walls: [], labels: [] };
  const spans = all.map(({ files }) => Math.max(1, Math.round(Math.sqrt(files.length) * 0.64 - 0.5)) * 2 + 1.7);
  const between = phone ? 2.4 : 3;
  const onShelf = phone ? [all.slice(0, 3), all.slice(3)] : [all];
  const long = (shelf: typeof all) => shelf.reduce((sum, folder) => sum + spans[all.indexOf(folder)] * 1.09 + between, -between);
  // On a phone the words take the top 330 points with their fade.
  const tile = Math.min((w - gutter * 2) / Math.max(...onShelf.map(long)), phone ? (h - 330 - 130) / 24 : (h - 330) / 17);
  onShelf.forEach((shelf, row) => {
    let x = w / 2 - (long(shelf) * tile) / 2;
    for (const folder of shelf) {
      const width = spans[all.indexOf(folder)] * tile;
      const band = Math.max(3, width * 0.045);
      const foot = phone ? (row ? h - 66 : h - 66 - 19 * tile - 58) : h - 96;
      const bottom = foot - band;
      const walls: Walls = { x: x + width * 0.545, width, top: 0, bottom, band };
      const { spots, top } = fill(folder.files.length, walls, tile);
      walls.top = Math.min(top - tile, bottom - width * 0.8);
      folder.files.forEach((file, i) => (shelves.boxes[file] = box(...spots[i], tile * 0.86)));
      shelves.walls.push(walls);
      shelves.labels.push({
        x: walls.x, y: foot + (phone ? 18 : 30), align: 'center', size: phone ? 12 : 17,
        title: folder.name, detail: `${folder.files.length} ${folder.files.length === 1 ? 'file' : 'files'}`,
      });
      x += width * 1.09 + between * tile;
    }
  });

  // The campaign folder, opened.
  const pictures: Scene = { boxes: shelves.boxes.map((item) => gone(item, h * 0.7)), walls: [], labels: [] };
  const campaign = all.find(({ name }) => name === 'campaigns')!.files;
  const area: Rect = phone ? { x: 0, y: h * 0.4, w, h: h * 0.6 } : { x: w * 0.4, y: 0, w: w * 0.6, h };
  const columns = 4;
  const rows = Math.ceil(campaign.length / columns);
  campaign.forEach((file, position) => {
    const cell = { w: area.w / columns, h: area.h / rows };
    const x = area.x + ((position % columns) + 0.5) * cell.w;
    const y = area.y + (Math.floor(position / columns) + 0.5) * cell.h;
    pictures.boxes[file] = box(x, y, cell.w - 6, cell.h - 6, 10);
    if (!photos.has(file)) {
      pictures.labels.push({ x: x - cell.w / 2 + 16, y: y + cell.h / 2 - 34, align: 'left', size: 13, title: files[file].key.split(phone ? '.' : '/').pop()! });
    }
  });

  // The same files by size, then beside what no folder shows.
  const map: Rect = phone
    ? { x: gutter, y: Math.max(h * 0.47, 392), w: w - gutter * 2, h: h - Math.max(h * 0.47, 392) - 24 }
    : { x: w * 0.4, y: 104, w: w * 0.6 - gutter, h: h - 104 - 40 };
  const drawTreemap = (area: Rect): Scene => {
    const scene: Scene = { boxes: empty(), walls: [], labels: [] };
    treemap(all.map(({ bytes }) => bytes), area).forEach((rect, position) => {
      const folder = all[position];
      const sorted = [...folder.files].sort((a, b) => files[b].bytes - files[a].bytes);
      const edge = Math.min(2, rect.w / 6, rect.h / 6);
      const inner = { x: rect.x + edge, y: rect.y + edge, w: rect.w - edge * 2, h: rect.h - edge * 2 };
      treemap(sorted.map((file) => files[file].bytes), inner).forEach((spot, i) => (scene.boxes[sorted[i]] = tileFrom(spot, 1.5)));
      if (rect.w > 90 && rect.h > 60) {
        const size = phone ? 12 : 17;
        const title = `${folder.name}  ${gigabytes(folder.bytes)}`;
        scene.labels.push({ x: rect.x + 12, y: rect.y + 1, align: 'left', size, title: title.length * size * 0.62 + 36 < rect.w ? title : folder.name, tag: true });
      }
    });
    return scene;
  };
  const sizes = drawTreemap(map);

  const uploads = files.map((_, i) => i).filter((i) => files[i].hidden === 'upload');
  const versions = files.map((_, i) => i).filter((i) => files[i].hidden === 'version').sort((a, b) => files[b].bytes - files[a].bytes);
  const total = (list: number[]) => list.reduce((sum, i) => sum + files[i].bytes, 0);
  const seen = total(order);
  const share = seen / (seen + total(uploads) + total(versions));
  const wide = map.w * share;
  const hidden = drawTreemap({ ...map, w: wide });
  const strip: Rect = { x: map.x + wide + 10, y: map.y, w: map.w - wide - 10, h: map.h };
  const cut = strip.h * (total(uploads) / (total(uploads) + total(versions)));
  const place = (list: number[], area: Rect) =>
    treemap(list.map((i) => files[i].bytes), area).forEach((rect, i) => (hidden.boxes[list[i]] = tileFrom(rect, 3)));
  place(uploads, { ...strip, h: cut - 4 });
  place(versions, { ...strip, y: strip.y + cut + 4, h: strip.h - cut - 4 });
  // Before their chapter the hidden ones wait below the spot they will take.
  for (const scene of [keys, shelves, pictures, sizes]) for (const i of [...uploads, ...versions]) scene.boxes[i] = gone(hidden.boxes[i], h * 0.5);

  // From one provider's bucket into another's.
  const travel = (to: 0 | 1): Scene => {
    // The buckets start below the words, which take the top 290 points with their fade.
    const width = phone ? w * 0.4 : Math.min(w * 0.3, h * 0.62, Math.max(80, (h - 370) / 1.155));
    const thick = width * 0.045;
    const bottom = h - (phone ? 92 : 80 + thick * 3);
    const walls = [0.27, 0.73].map((x): Walls => ({ x: w * x, width: width - thick * 2, top: bottom - width * (phone ? 1.55 : 1.02), bottom, band: thick }));
    const scene: Scene = {
      boxes: hidden.boxes.map((item) => gone(item, h * 0.4)), walls,
      labels: ['Amazon S3', 'Cloudflare R2'].map((title, i) => ({ x: walls[i].x, y: bottom + thick * 3 + (phone ? 20 : 34), title, align: 'center', size: phone ? 15 : 22 })),
    };
    pack(scene.boxes, walls[to], walls[to].width * (phone ? 0.62 : 0.4), walls[to].top - walls[to].width * 0.06);
    return scene;
  };

  return [opening, keys, shelves, pictures, sizes, hidden, travel(0), travel(1)];
}
